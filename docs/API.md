# Meridian — Frozen Module API Contract

This document freezes the **public interface** of every module so they can be implemented in parallel
without guessing each other's signatures. Implement exactly these surfaces. Domain types come from
`MeridianModels` (already built). Methodology/formulas come from `docs/CONTRACTS.md` (authoritative).

**Shared constants**

- App Group identifier: `group.com.fyc.meridian`
- Background refresh task id: `com.fyc.meridian.refresh`
- Notification times: 10:00 and 14:30 local (`RunSession.scheduledHour/Minute`).

**How to verify a package compiles** (run from the package directory):

```sh
SDK=$(xcrun --sdk iphonesimulator --show-sdk-path)
swift build --sdk "$SDK" -Xswiftc -target -Xswiftc arm64-apple-ios18.0-simulator
```

For packages with tests, also `swift test --sdk "$SDK" -Xswiftc -target -Xswiftc arm64-apple-ios18.0-simulator`
(Swift Testing: `import Testing`, `@Test`, `#expect`). 2-space indentation everywhere.

---

## MeridianEngine  (deps: MeridianModels)

Pure, deterministic, no I/O, no `Date()` inside formulas. Implements CONTRACTS.md §2–4 exactly.

```swift
public enum EngineConstants {
  public static let weights: [FactorKind: Double]   // == FactorKind.defaultWeight, sums to 1
  public static let erpLow = -0.01
  public static let erpHigh = 0.06
  public static let trendPeak = 0.02
  public static let trendWidth = 0.12
  public static let incomeFull = 0.05
  public static let macroSlope = 200.0
  public static let convictionHighMargin = 0.08
  public static let convictionModerateMargin = 0.03
  public static func sigmoid(_ x: Double) -> Double
}

public enum RecommendationEngine {
  /// Score one index. `rank` in the returned result is a placeholder (0); ranking is assigned by `recommend`.
  public static func score(index: MarketIndex, snapshot: IndexSnapshot) -> IndexResult

  /// Full run: scores every index that has a matching snapshot, ranks per CONTRACTS §3, returns a
  /// Recommendation with `changeExplanation == nil`. `date` is start-of-day; `generatedAt` is the run time.
  public static func recommend(
    date: Date, session: RunSession, generatedAt: Date,
    indices: [MarketIndex], snapshots: [IndexSnapshot]
  ) -> Recommendation

  /// Compare two same-day runs and build the change explanation (drivers, conviction, risks, prose) per
  /// CONTRACTS §4. Snapshot maps are keyed by `indexID` and used for trend-break / stale-data detection.
  public static func explainChange(
    morning: Recommendation, afternoon: Recommendation,
    indices: [MarketIndex],
    morningSnapshots: [String: IndexSnapshot],
    afternoonSnapshots: [String: IndexSnapshot]
  ) -> ChangeExplanation
}
```

Tests (`MeridianEngineTests`): each factor formula at known inputs; missing-factor renormalization;
deterministic tie-break; full-pipeline fixture; change engine for changed AND unchanged cases (assert
drivers ordering, conviction, and the exact set of risk flags).

---

## MeridianMarketData  (deps: MeridianModels, resource: seed.json)

```swift
/// The decoded seed file shape (see CONTRACTS §5).
public struct SeedDataset: Codable, Sendable {
  public struct Fundamentals: Codable, Sendable {
    public var price, cape, trailingPE, dividendYield, tenYearYield, tenYearYieldPrior: Double
  }
  public struct Entry: Codable, Sendable {
    public var indexID: String
    public var closeHistory: [Double]
    public var morning: Fundamentals
    public var afternoon: Fundamentals
  }
  public var schemaVersion: Int
  public var asOfDate: String
  public var indices: [Entry]
}

public protocol MarketDataProviding: Sendable {
  /// Snapshots for the given run. `date` is the trading day (local). Implementations set `provenance`.
  func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot]
}

/// Loads the bundled seed and yields snapshots with `provenance == .seed`. Always succeeds offline.
public struct SeedMarketDataProvider: MarketDataProviding {
  public init()
  public static func loadSeed() throws -> SeedDataset           // decodes Bundle.module seed.json
}

/// Fetches anonymous, read-only public quotes; on any failure the caller falls back to seed/cache.
/// For now this may be a thin stub that throws `MarketDataError.unavailable` — the protocol shape is what
/// matters. Provenance == .live when it does return data.
public struct LiveMarketDataProvider: MarketDataProviding {
  public init(session: URLSession = .shared)
}

public enum MarketDataError: Error, Sendable { case unavailable, decodingFailed }
```

The seed→snapshot mapping: combine the shared `closeHistory` with each run's fundamentals; `asOf` = the
run's scheduled time on `date` in the local zone; `provenance = .seed`. Tests: decode the bundled seed,
assert 10 indices, both runs present, morning≠afternoon for `hsi`.

---

## MeridianStore  (deps: MeridianModels; @MainActor)

SwiftData persistence in the App Group container so the widget can read it. Persist `Recommendation` and
cached snapshots. Store the `Recommendation` as an encoded blob plus queryable fields to avoid modelling
the whole graph.

```swift
@MainActor public final class MeridianStore {
  public static let appGroupID = "group.com.fyc.meridian"
  public let modelContainer: ModelContainer
  /// `inMemory` for tests/previews; otherwise the shared App Group store.
  public init(inMemory: Bool = false) throws

  public func save(_ recommendation: Recommendation) throws
  public func recommendation(on date: Date, session: RunSession) -> Recommendation?
  public func recentRecommendations(limit: Int) -> [Recommendation]

  public func cacheSnapshots(_ snapshots: [IndexSnapshot], for session: RunSession, on date: Date) throws
  public func cachedSnapshots(for session: RunSession, on date: Date) -> [IndexSnapshot]
}
```

`@Model` classes are internal to the package. Provide a SwiftUI preview/in-memory convenience.

---

## MeridianServices  (deps: Models, MarketData, Engine, Store; @MainActor)

The orchestration layer the app drives. This is the single `@Observable` the UI observes.

```swift
@MainActor @Observable public final class RecommendationStore {
  public private(set) var today: Recommendation?         // the latest run for today
  public private(set) var morning: Recommendation?       // today's morning run, if any
  public private(set) var history: [Recommendation]      // recent days, newest first
  public private(set) var isRefreshing: Bool
  public private(set) var lastError: String?

  public init(store: MeridianStore, provider: MarketDataProviding)
  /// Convenience composition root for the app (seed provider + shared store).
  public static func live() throws -> RecommendationStore
  /// In-memory store seeded from the bundled data, for previews/tests.
  public static func preview() -> RecommendationStore

  /// Load persisted state; if today has no run yet, compute from seed so the UI is never empty.
  public func bootstrap(now: Date) async
  /// Run a refresh. If `session` is nil, infer from `now` (before 14:30 → morning, else afternoon).
  /// Fetches via provider (falling back to cache/seed), scores, persists, computes change explanation
  /// when both runs exist, and writes the WidgetSnapshot.
  public func refresh(session: RunSession?, now: Date) async
}

/// Bridges the latest pick into the App Group for the widget. Small Codable payload.
public enum WidgetBridge {
  public static func write(_ snapshot: WidgetSnapshot)
  public static func read() -> WidgetSnapshot?
  static func makeSnapshot(from recommendation: Recommendation, indices: [MarketIndex]) -> WidgetSnapshot
}

@MainActor public final class NotificationScheduler {
  public init()
  public func requestAuthorization() async -> Bool
  public func scheduleDailyRuns()    // two UNCalendarNotificationTriggers at 10:00 / 14:30 local
}

public enum BackgroundRefresh {
  public static let taskID = "com.fyc.meridian.refresh"
  public static func register(handler: @escaping @Sendable () async -> Void)  // BGTaskScheduler
  public static func schedule()
}
```

Tests (`MeridianServicesTests`): `refresh` on a `.preview()` store produces a non-nil `today`; afternoon
refresh after a morning run yields a `changeExplanation` with `changed == true` (given seed). Use injected
fixed `now`.

---

## MeridianDesignSystem  (already implemented — do not rewrite)

Available surface to use from Features/Widgets: `Color.appBackground/appCard/appChip/appAccent/appTeal/
appWarmTag/appInk/appPositive/appCaution`, `Font.appLargeTitle/appTitle/appHeadline/serifTitle(_:weight:)/
appNumber(_:weight:)`, `.appScreenBackground()`, `.softCard(padding:cornerRadius:)`, `.chip()`,
`SerifPageHeader(_:subtitle:)`, button styles `.inkPill/.softPill/.circleIcon`, and components
`AttractivenessGauge(score:)`, `FactorBar(_:)`, `ConvictionBadge(_:)`, `RiskCallout(_:)`, `IndexRow(rank:
name:regionFlag:attractiveness:isWinner:)`, `Sparkline(values:)`.

---

## MeridianFeatures  (deps: Models, DesignSystem, Services, Engine; @MainActor)

SwiftUI screens. **No ViewModels** — views read `@Environment(RecommendationStore.self)` and own only
`@State`. Use the design system exclusively (no hard-coded colors/fonts).

```swift
public enum RouterDestination: Hashable, Sendable {
  case indexDetail(indexID: String)
  case methodology
  case history
  case settings
}

@MainActor @Observable public final class Router {
  public var path: [RouterDestination]
  public init()
  public func push(_ d: RouterDestination)
}

/// The app's root. Hosts a NavigationStack bound to a Router and shows TodayView. Expects a
/// `RecommendationStore` in the environment.
public struct RootView: View { public init() }
```

Screens to build (public `init()` each, internal is fine for sub-views):

- **TodayView** — hero: the pick (name, region flag, `AttractivenessGauge`, `ConvictionBadge`), a one-line
  rationale, the `FactorBar` breakdown, and — when `today.changeExplanation?.changed == true` — a
  "Why it changed this afternoon" card with the driver(s) and `RiskCallout`s. A "View full ranking"
  affordance, and a compact ranked list (`IndexRow`). Pull-to-refresh calls `store.refresh(session: nil,
  now: .now)`. Empty/loading states honour `isRefreshing` / `lastError`.
- **IndexDetailView(indexID:)** — one index: `Sparkline` of closeHistory, each factor via `FactorBar`,
  the raw inputs (CAPE, PE, yield, ERP), provenance.
- **HistoryView** — `store.history` grouped by day, each row showing morning/afternoon picks and whether
  it changed.
- **MethodologyView** — explains the five factors (`FactorKind.allCases`: title, blurb, weight) and the
  conviction/risk logic in plain language. Static, editorial.
- **SettingsView** — notification toggle (calls `NotificationScheduler`), data-source note, the
  disclaimer ("not financial advice"), version.

---

## App target `Meridian/`  (sources in `Meridian/`)

```swift
// MeridianApp.swift — composition root
@main struct MeridianApp: App {
  // Build MeridianStore + SeedMarketDataProvider + RecommendationStore.live(); inject the
  // RecommendationStore into the environment; on launch task call bootstrap(now:) then refresh(session:
  // nil, now:); register BackgroundRefresh and request notification auth + scheduleDailyRuns().
  var body: some Scene { WindowGroup { RootView() } }
}
```

Keep the app target thin — composition + lifecycle only. All logic lives in packages.

## Widget extension `MeridianWidgets/`  (sources in `MeridianWidgets/`)

```swift
// MeridianWidgetBundle.swift
@main struct MeridianWidgetBundle: WidgetBundle { var body: some Widget { MeridianWidget() } }
```

- `MeridianWidget` — `StaticConfiguration`; `TimelineProvider` reads `WidgetBridge.read()` (App Group),
  falling back to `WidgetSnapshot.placeholder`. Supports `.systemSmall`, `.systemMedium`, and the
  `.accessoryRectangular` Lock-screen family.
- Widget views use `MeridianDesignSystem` tokens so they match the app: the pick's short name, region
  flag, a compact score (small `AttractivenessGauge` or text), the headline, and a subtle "changed" mark
  when `changedFromMorning`.
- The widget does **not** import Engine/Services/Store beyond `WidgetBridge` reads — keep it tiny. (It may
  link `MeridianStore` only if needed for the App Group defaults; prefer reading the shared payload.)
```
