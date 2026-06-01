import Foundation
import MeridianModels

/// A source of `IndexSnapshot`s for a given run. The orchestration layer asks a provider for the field's
/// snapshots, falling back live → cached → seed (see `docs/CONTRACTS.md` §1).
public protocol MarketDataProviding: Sendable {
  /// Snapshots for the given run. `date` is the trading day (local). Implementations set `provenance`.
  func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot]
}

/// Errors a market-data provider can surface. Callers fall back to cache/seed on any of these.
public enum MarketDataError: Error, Sendable {
  /// No data could be produced (e.g. offline, or the live source is not yet implemented).
  case unavailable
  /// A response was received but could not be decoded into the expected shape.
  case decodingFailed
}
