import Foundation
import MeridianEngine
import MeridianMarketData
import MeridianModels
import MeridianStore
import OSLog

private let logger = Logger(subsystem: "com.fyc.meridian", category: "Store")

/// The single `@Observable` orchestration layer the UI watches. It owns the twice-daily refresh pipeline:
/// gather snapshots (live → cached → seed), score them with the pure `RecommendationEngine`, persist the
/// result, compute the afternoon change explanation when both runs exist, and publish a tiny
/// `WidgetSnapshot` into the App Group. All UI-facing state is read-only from the outside.
@MainActor
@Observable
public final class RecommendationStore {
  /// The latest run for today (afternoon if present, otherwise morning).
  public private(set) var today: Recommendation?
  /// Today's morning run, if one has been computed.
  public private(set) var morning: Recommendation?
  /// Recent recommendations, newest first.
  public private(set) var history: [Recommendation]
  /// The snapshots behind the latest run, keyed by `indexID`, so detail screens can show raw inputs
  /// (price history, CAPE, PE, yields) without re-fetching.
  public private(set) var latestSnapshots: [String: IndexSnapshot] = [:]
  /// True while a refresh is in flight, for loading affordances.
  public private(set) var isRefreshing: Bool
  /// A human-readable description of the last failure, or `nil` when the last run succeeded.
  public private(set) var lastError: String?
  /// The last successful refresh time, for the UI to show data freshness.
  public private(set) var lastSuccessfulRefresh: Date?
  /// How many of the current run's indices used live vs cached vs seed data.
  public private(set) var provenanceSummary: (live: Int, cached: Int, seed: Int) = (0, 0, 0)
  /// Duration of the last refresh cycle in seconds, for performance monitoring.
  public private(set) var lastRefreshDuration: TimeInterval?

  private let store: MeridianStore
  private let provider: MarketDataProviding
  private let debounceInterval: TimeInterval
  private var activeRefreshes = 0
  private var lastRefreshStart: Date?

  public init(store: MeridianStore, provider: MarketDataProviding, debounceInterval: TimeInterval = 30) {
    self.store = store
    self.provider = provider
    self.debounceInterval = debounceInterval
    today = nil
    morning = nil
    history = []
    isRefreshing = true
    lastError = nil
  }

  /// Composition root for the app: live market data (Sina + East Money) over the shared App Group store.
  /// The refresh pipeline falls back to cache then seed if live fetching fails.
  public static func live() throws -> RecommendationStore {
    let store = try MeridianStore()
    return RecommendationStore(store: store, provider: LiveMarketDataProvider())
  }

  /// In-memory store seeded from the bundled data, for previews and tests. Debounce disabled.
  public static func preview() -> RecommendationStore {
    RecommendationStore(store: .preview(), provider: SeedMarketDataProvider(), debounceInterval: 0)
  }

  // MARK: - Lifecycle

  /// Load persisted state instantly so the UI can render the last known read on launch. The caller
  /// (`launch()`) follows this with a `refresh` to bring the current session up to date — keeping exactly
  /// one refresh per launch.
  public func bootstrap(now: Date) async {
    store.pruneOldData()
    reloadState(now: now)
    // If no persisted data exists (first launch), score from seed immediately so the UI is never empty
    // while waiting for the (potentially slow) live fetch.
    if today == nil {
      let session = Self.inferSession(now: now)
      if let seedSnapshots = try? await SeedMarketDataProvider().snapshots(for: session, on: now) {
        let day = Calendar.current.startOfDay(for: now)
        let recommendation = RecommendationEngine.recommend(
          date: day, session: session, generatedAt: now,
          indices: MarketIndex.catalog, snapshots: seedSnapshots
        )
        today = recommendation
        if session == .morning { morning = recommendation }
        history = [recommendation]
        latestSnapshots = Self.keyed(seedSnapshots)
      }
    }
  }

  /// Run a refresh for `session` (inferred from `now` when nil: before 14:30 local → morning, else
  /// afternoon). Fetches via the provider — falling back to the cache, then the seed, on error — scores the
  /// field, persists it, attaches the change explanation once both of today's runs exist, and writes the
  /// widget payload.
  public func refresh(session: RunSession?, now: Date) async {
    // Debounce: skip if a refresh started less than debounceInterval ago (wall-clock)
    let wallClock = Date.now
    if let last = lastRefreshStart, wallClock.timeIntervalSince(last) < debounceInterval {
      return
    }
    lastRefreshStart = wallClock

    let session = session ?? Self.inferSession(now: now)
    activeRefreshes += 1
    isRefreshing = true
    lastError = nil
    defer {
      activeRefreshes -= 1
      isRefreshing = activeRefreshes > 0
    }

    let snapshots = await snapshots(for: session, on: now)
    guard !Task.isCancelled else { return }
    try? store.cacheSnapshots(snapshots, for: session, on: now)

    // Score on a background thread so the main thread stays free to render the loading state.
    let day = Calendar.current.startOfDay(for: now)
    let capturedSnapshots = snapshots
    let recommendation = await Task.detached(priority: .userInitiated) {
      RecommendationEngine.recommend(
        date: day,
        session: session,
        generatedAt: now,
        indices: MarketIndex.catalog,
        snapshots: capturedSnapshots
      )
    }.value

    guard !Task.isCancelled else { return }

    var persisted = true
    do {
      try store.save(recommendation)
    } catch {
      persisted = false
      lastError = "Couldn't save this read locally — showing it for now."
    }

    attachChangeExplanationIfPossible(on: now)
    reloadState(now: now)
    if lastError == nil { lastSuccessfulRefresh = now }
    lastRefreshDuration = Date.now.timeIntervalSince(wallClock)

    let score = Int((recommendation.winner?.attractiveness ?? 0) * 100)
    let count = recommendation.ranked.count
    let duration = String(format: "%.1fs", lastRefreshDuration ?? 0)
    logger.info(
      "Refresh complete: \(session.rawValue) session, winner=\(recommendation.winnerID), score=\(score), indices=\(count), persisted=\(persisted), duration=\(duration)"
    )

    // Guarantee the UI is never empty: if persistence failed (so the store read came back without this
    // run), publish the freshly computed recommendation straight from memory.
    if !persisted, today == nil {
      today = recommendation
      if session == .morning { morning = recommendation }
      if history.isEmpty { history = [recommendation] }
      latestSnapshots = Self.keyed(snapshots)
    }

    publishWidgetSnapshot()
  }

  // MARK: - Pipeline steps

  /// Snapshots for the run: live provider first, falling back to the day's cache, then the bundled seed.
  /// Sets `lastError` when the provider fails so the UI can surface a calm, honest message.
  /// When live returns a partial set, fills gaps from cache/seed so all catalog indices participate.
  private func snapshots(for session: RunSession, on date: Date) async -> [IndexSnapshot] {
    do {
      let live = try await provider.snapshots(for: session, on: date)
      return await fillGaps(live, session: session, on: date)
    } catch is CancellationError {
      return []
    } catch {
      lastError = Self.friendlyError(error)
      let cached = store.cachedSnapshots(for: session, on: date)
      if !cached.isEmpty { return await fillGaps(cached, session: session, on: date) }
      return await (try? SeedMarketDataProvider().snapshots(for: session, on: date)) ?? []
    }
  }

  /// Fill in missing indices from cache or seed so the engine scores the full catalog.
  private func fillGaps(
    _ primary: [IndexSnapshot],
    session: RunSession,
    on date: Date
  ) async -> [IndexSnapshot] {
    let catalogIDs = Set(MarketIndex.catalog.map(\.id))
    let presentIDs = Set(primary.map(\.indexID))
    let missingIDs = catalogIDs.subtracting(presentIDs)
    guard !missingIDs.isEmpty else { return primary }

    let cached = store.cachedSnapshots(for: session, on: date)
    let seed = await (try? SeedMarketDataProvider().snapshots(for: session, on: date)) ?? []
    let cachedByID = Dictionary(cached.map { ($0.indexID, $0) }, uniquingKeysWith: { first, _ in first })
    let seedByID = Dictionary(seed.map { ($0.indexID, $0) }, uniquingKeysWith: { first, _ in first })

    var merged = primary
    for id in missingIDs {
      if let cached = cachedByID[id] {
        merged.append(cached)
      } else if let seeded = seedByID[id] {
        merged.append(seeded)
      }
    }
    return merged
  }

  /// When both of today's runs are persisted, compute the change explanation and attach it to the
  /// afternoon recommendation (re-saving it with the same identity).
  private func attachChangeExplanationIfPossible(on date: Date) {
    guard let morningRun = store.recommendation(on: date, session: .morning),
          let afternoonRun = store.recommendation(on: date, session: .afternoon)
    else { return }

    let morningSnapshots = Self.keyed(store.cachedSnapshots(for: .morning, on: date))
    let afternoonSnapshots = Self.keyed(store.cachedSnapshots(for: .afternoon, on: date))

    let explanation = RecommendationEngine.explainChange(
      morning: morningRun,
      afternoon: afternoonRun,
      indices: MarketIndex.catalog,
      morningSnapshots: morningSnapshots,
      afternoonSnapshots: afternoonSnapshots
    )

    let updated = Recommendation(
      id: afternoonRun.id,
      date: afternoonRun.date,
      session: afternoonRun.session,
      generatedAt: afternoonRun.generatedAt,
      ranked: afternoonRun.ranked,
      winnerID: afternoonRun.winnerID,
      changeExplanation: explanation
    )
    try? store.save(updated)
  }

  /// Refresh the published state from the persisted store for the given day.
  private func reloadState(now: Date) {
    let morningRun = store.recommendation(on: now, session: .morning)
    let afternoonRun = store.recommendation(on: now, session: .afternoon)
    morning = morningRun
    today = afternoonRun ?? morningRun
    history = store.recentRecommendations(limit: 30)

    // Surface the snapshots behind whichever run is current, for the detail screens.
    let currentSession: RunSession = afternoonRun != nil ? .afternoon : .morning
    let snapshots = store.cachedSnapshots(for: currentSession, on: now)
    if !snapshots.isEmpty {
      latestSnapshots = Self.keyed(snapshots)
      let live = snapshots.count(where: { $0.provenance == .live })
      let cached = snapshots.count(where: { $0.provenance == .cached })
      let seed = snapshots.count(where: { $0.provenance == .seed })
      provenanceSummary = (live: live, cached: cached, seed: seed)
    }
  }

  /// Build and write the App Group widget payload from the latest run, if any.
  private func publishWidgetSnapshot() {
    guard let latest = today else { return }
    WidgetBridge.write(WidgetBridge.makeSnapshot(from: latest, indices: MarketIndex.catalog))
  }

  // MARK: - Helpers

  /// Before 14:30 local → morning; at or after → afternoon.
  private static func inferSession(now: Date) -> RunSession {
    let components = Calendar.current.dateComponents([.hour, .minute], from: now)
    let minutes = (components.hour ?? 0) * 60 + (components.minute ?? 0)
    let cutoff = RunSession.afternoon.scheduledHour * 60 + RunSession.afternoon.scheduledMinute
    return minutes < cutoff ? .morning : .afternoon
  }

  /// Index snapshots keyed by `indexID`, as the change engine expects.
  private static func keyed(_ snapshots: [IndexSnapshot]) -> [String: IndexSnapshot] {
    Dictionary(snapshots.map { ($0.indexID, $0) }, uniquingKeysWith: { first, _ in first })
  }

  /// Human-friendly error description for the UI banner.
  private static func friendlyError(_ error: Error) -> String {
    let nsError = error as NSError
    guard nsError.domain == NSURLErrorDomain else {
      return "Live data unavailable — using cached data."
    }
    switch nsError.code {
    case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost:
      return "No internet connection — showing cached data."
    case NSURLErrorTimedOut:
      return "Request timed out — showing cached data."
    case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
      return "Market data server unreachable — showing cached data."
    default:
      return "Live data unavailable — showing cached data."
    }
  }
}
