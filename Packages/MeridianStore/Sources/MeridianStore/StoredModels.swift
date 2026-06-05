import Foundation
import SwiftData

// MARK: - Schema versioning

enum MeridianSchemaV1: VersionedSchema {
  static var versionIdentifier: Schema.Version {
    Schema.Version(1, 0, 0)
  }

  static var models: [any PersistentModel.Type] {
    [StoredRecommendation.self, StoredSnapshots.self]
  }
}

enum MeridianMigrationPlan: SchemaMigrationPlan {
  static var schemas: [any VersionedSchema.Type] {
    [MeridianSchemaV1.self]
  }

  static var stages: [MigrationStage] {
    []
  }
}

// MARK: - Models

/// A persisted `Recommendation`, stored as an encoded blob plus a few queryable columns so we can
/// fetch by `(day, session)` and list the most recent runs without modelling the whole object graph.
@Model
final class StoredRecommendation {
  /// Start-of-day (local) the recommendation belongs to. Used for `(day, session)` lookups.
  var day: Date
  /// `RunSession.rawValue` — kept as a plain string so predicates stay simple.
  var sessionRaw: String
  /// The instant the run was computed; the sort key for "recent" listings.
  var generatedAt: Date
  /// The JSON-encoded `Recommendation`.
  var blob: Data

  init(day: Date, sessionRaw: String, generatedAt: Date, blob: Data) {
    self.day = day
    self.sessionRaw = sessionRaw
    self.generatedAt = generatedAt
    self.blob = blob
  }
}

/// Cached `IndexSnapshot`s for one run, stored as an encoded blob keyed by `(day, session)`.
@Model
final class StoredSnapshots {
  /// Start-of-day (local) the snapshots belong to.
  var day: Date
  /// `RunSession.rawValue`.
  var sessionRaw: String
  /// The JSON-encoded `[IndexSnapshot]`.
  var blob: Data

  init(day: Date, sessionRaw: String, blob: Data) {
    self.day = day
    self.sessionRaw = sessionRaw
    self.blob = blob
  }
}
