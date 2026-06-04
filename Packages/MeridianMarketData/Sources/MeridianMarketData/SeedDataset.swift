import Foundation
import MeridianModels

/// The decoded shape of the bundled `seed.json` (see `docs/CONTRACTS.md` §5).
///
/// The seed ships with the app so Meridian works fully offline on first launch and so the change engine
/// has demonstrable data. `closeHistory` is shared by both runs of a day (daily closes don't move
/// intraday); the two runs differ only in `price` and the fundamental fields.
public struct SeedDataset: Codable, Sendable {
  /// The fundamental inputs for one run of one index. Most are present in the seed; some indices
  /// (e.g. goldetf) lack PE/CAPE. The engine treats the corresponding `IndexSnapshot` fields as optional
  /// and renormalizes when a source omits one.
  public struct Fundamentals: Codable, Sendable {
    public var price: Double
    public var cape: Double?
    public var trailingPE: Double?
    public var dividendYield: Double
    public var tenYearYield: Double
    public var tenYearYieldPrior: Double
  }

  /// One catalog index: its shared close history plus the morning and afternoon fundamentals.
  public struct Entry: Codable, Sendable {
    /// Must match a `MarketIndex.catalog` id.
    public var indexID: String
    /// Recent daily closes, oldest → newest, through the prior close. Shared by both runs.
    public var closeHistory: [Double]
    public var morning: Fundamentals
    public var afternoon: Fundamentals
  }

  public var schemaVersion: Int
  /// The local trading day the seed represents, encoded as `yyyy-MM-dd`.
  public var asOfDate: String
  public var indices: [Entry]
}

public extension SeedDataset.Entry {
  /// The fundamentals to use for a given run.
  func fundamentals(for session: RunSession) -> SeedDataset.Fundamentals {
    switch session {
    case .morning: morning
    case .afternoon: afternoon
    }
  }
}
