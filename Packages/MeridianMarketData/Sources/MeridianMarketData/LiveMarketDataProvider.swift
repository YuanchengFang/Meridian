import Foundation
import MeridianModels

/// Fetches anonymous, read-only public quotes for the catalog. On any failure the caller is expected to
/// fall back to cached or seed data, so this type never has to succeed for the app to work.
///
/// Live fetching is future work. The protocol shape is what matters today: this stub always throws
/// `MarketDataError.unavailable` so the composition root degrades gracefully to the seed. When implemented
/// it will build the same `IndexSnapshot` shape with `provenance == .live`, leaving any field a source
/// omits as `nil` for the engine to renormalize.
public struct LiveMarketDataProvider: MarketDataProviding {
  private let session: URLSession

  public init(session: URLSession = .shared) {
    self.session = session
  }

  public func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot] {
    // No public endpoint is wired yet. Signal unavailability so callers fall back to cache/seed.
    throw MarketDataError.unavailable
  }
}
