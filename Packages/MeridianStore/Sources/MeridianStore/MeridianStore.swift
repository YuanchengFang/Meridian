import Foundation
import MeridianModels
import SwiftData

/// SwiftData persistence for Meridian, living in the shared App Group container so the widget can read
/// the same store. Recommendations and cached snapshots are persisted as encoded blobs plus a few
/// queryable fields (`day`, `session`), which keeps the schema tiny and the domain types canonical.
@MainActor
public final class MeridianStore {
  /// The shared App Group identifier the app, widget, and store all agree on.
  public static let appGroupID = "group.com.fyc.meridian"

  public let modelContainer: ModelContainer

  /// Pass `inMemory: true` for tests and SwiftUI previews; otherwise the shared App Group store is used
  /// when available, falling back to the app's local container when it is not.
  public init(inMemory: Bool = false) throws {
    let schema = Schema([StoredRecommendation.self, StoredSnapshots.self])
    let configuration = if inMemory {
      ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
    } else if Self.appGroupIsAvailable {
      ModelConfiguration(schema: schema, groupContainer: .identifier(Self.appGroupID))
    } else {
      // The App Group container isn't reachable (e.g. an unsigned simulator build with no embedded
      // entitlements). Rather than trap inside SwiftData, fall back to the app's own container so the
      // app still runs. In this mode the widget can't see shared data — acceptable for development.
      ModelConfiguration(schema: schema)
    }
    modelContainer = try ModelContainer(for: schema, configurations: [configuration])
  }

  /// Whether the shared App Group container is actually resolvable at runtime. Asking SwiftData for a
  /// `groupContainer` that the entitlements don't grant is a fatal error, so we probe the filesystem first.
  static var appGroupIsAvailable: Bool {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) != nil
  }

  /// The main-actor context backing every read and write.
  private var context: ModelContext {
    modelContainer.mainContext
  }

  // MARK: - Recommendations

  /// Persist a recommendation, replacing any existing run for the same `(day, session)`.
  public func save(_ recommendation: Recommendation) throws {
    let day = Self.startOfDay(recommendation.date)
    let sessionRaw = recommendation.session.rawValue
    let blob = try Self.encoder.encode(recommendation)

    try deleteRecommendations(day: day, sessionRaw: sessionRaw)
    context.insert(
      StoredRecommendation(
        day: day,
        sessionRaw: sessionRaw,
        generatedAt: recommendation.generatedAt,
        blob: blob
      )
    )
    try context.save()
  }

  /// The recommendation for a specific run, if one was persisted.
  public func recommendation(on date: Date, session: RunSession) -> Recommendation? {
    let day = Self.startOfDay(date)
    let sessionRaw = session.rawValue
    var descriptor = FetchDescriptor<StoredRecommendation>(
      predicate: #Predicate { $0.day == day && $0.sessionRaw == sessionRaw }
    )
    descriptor.fetchLimit = 1
    guard let stored = try? context.fetch(descriptor).first else { return nil }
    return try? Self.decoder.decode(Recommendation.self, from: stored.blob)
  }

  /// The most recently generated recommendations, newest first.
  public func recentRecommendations(limit: Int) -> [Recommendation] {
    guard limit > 0 else { return [] }
    var descriptor = FetchDescriptor<StoredRecommendation>(
      sortBy: [SortDescriptor(\.generatedAt, order: .reverse)]
    )
    descriptor.fetchLimit = limit
    guard let stored = try? context.fetch(descriptor) else { return [] }
    return stored.compactMap { try? Self.decoder.decode(Recommendation.self, from: $0.blob) }
  }

  // MARK: - Cached snapshots

  /// Cache the snapshots for one run, replacing any existing cache for the same `(day, session)`.
  public func cacheSnapshots(_ snapshots: [IndexSnapshot], for session: RunSession, on date: Date) throws {
    let day = Self.startOfDay(date)
    let sessionRaw = session.rawValue
    let blob = try Self.encoder.encode(snapshots)

    try deleteSnapshots(day: day, sessionRaw: sessionRaw)
    context.insert(StoredSnapshots(day: day, sessionRaw: sessionRaw, blob: blob))
    try context.save()
  }

  /// The cached snapshots for a run, or an empty array when nothing is cached.
  public func cachedSnapshots(for session: RunSession, on date: Date) -> [IndexSnapshot] {
    let day = Self.startOfDay(date)
    let sessionRaw = session.rawValue
    var descriptor = FetchDescriptor<StoredSnapshots>(
      predicate: #Predicate { $0.day == day && $0.sessionRaw == sessionRaw }
    )
    descriptor.fetchLimit = 1
    guard let stored = try? context.fetch(descriptor).first,
          let snapshots = try? Self.decoder.decode([IndexSnapshot].self, from: stored.blob)
    else { return [] }
    return snapshots
  }

  // MARK: - Helpers

  private func deleteRecommendations(day: Date, sessionRaw: String) throws {
    try context.delete(
      model: StoredRecommendation.self,
      where: #Predicate { $0.day == day && $0.sessionRaw == sessionRaw }
    )
  }

  private func deleteSnapshots(day: Date, sessionRaw: String) throws {
    try context.delete(
      model: StoredSnapshots.self,
      where: #Predicate { $0.day == day && $0.sessionRaw == sessionRaw }
    )
  }

  // MARK: - Maintenance

  /// Delete recommendations and snapshots older than `retentionDays` (default 60). Call periodically
  /// (e.g. once per foreground launch) to prevent unbounded storage growth.
  public func pruneOldData(olderThan retentionDays: Int = 60) {
    let calendar = Calendar.current
    guard let cutoff = calendar.date(byAdding: .day, value: -retentionDays, to: .now) else { return }
    let cutoffDay = Self.startOfDay(cutoff)
    try? context.delete(
      model: StoredRecommendation.self,
      where: #Predicate { $0.day < cutoffDay }
    )
    try? context.delete(
      model: StoredSnapshots.self,
      where: #Predicate { $0.day < cutoffDay }
    )
    try? context.save()
  }

  /// Start-of-day in the device's local zone — the canonical `day` key for `(day, session)` lookups.
  static func startOfDay(_ date: Date) -> Date {
    Calendar.current.startOfDay(for: date)
  }

  private static let encoder = JSONEncoder()
  private static let decoder = JSONDecoder()
}

public extension MeridianStore {
  /// A throwaway in-memory store for SwiftUI previews and tests. Traps on failure — previews want a value.
  static func preview() -> MeridianStore {
    do {
      return try MeridianStore(inMemory: true)
    } catch {
      fatalError("Failed to build in-memory MeridianStore: \(error)")
    }
  }
}
