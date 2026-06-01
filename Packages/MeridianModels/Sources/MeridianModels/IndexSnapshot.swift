import Foundation

/// Where a snapshot's numbers came from. Drives confidence and risk flags in the UI: live data earns full
/// confidence; seed/cached data is honest about being stale.
public enum DataProvenance: String, Codable, Sendable, Hashable {
  /// Freshly fetched from the public market-data endpoint during this run.
  case live
  /// Read from the local SwiftData cache (a previous live fetch).
  case cached
  /// The bundled seed dataset that ships with the app so it always works offline.
  case seed

  public var isFresh: Bool {
    self == .live
  }
}

/// A point-in-time observation of an index: its latest price, the recent close history (for the trend
/// factor and sparklines), and the fundamental inputs the engine needs. All fundamental fields are
/// optional so the engine can gracefully renormalize when a data source omits one.
public struct IndexSnapshot: Codable, Sendable, Hashable, Identifiable {
  /// Matches `MarketIndex.id`.
  public let indexID: String
  /// The instant these observations are valid for.
  public let asOf: Date
  /// Latest (possibly intraday) price level of the index.
  public let price: Double
  /// Recent daily closes, oldest → newest, used to compute the 200-day moving average and sparklines.
  /// Should contain up to ~220 entries; the engine uses the trailing 200.
  public let closeHistory: [Double]
  /// Cyclically adjusted price/earnings (Shiller CAPE). Optional — falls back to `trailingPE`.
  public let cape: Double?
  /// Trailing twelve-month price/earnings.
  public let trailingPE: Double?
  /// Trailing dividend yield as a fraction (0.018 = 1.8%).
  public let dividendYield: Double?
  /// Local 10-year sovereign bond yield as a fraction (0.043 = 4.3%), for the equity risk premium.
  public let tenYearYield: Double?
  /// The local 10-year yield ~30 days earlier, for the macro (rate-direction) overlay.
  public let tenYearYieldPrior: Double?
  public let provenance: DataProvenance

  public var id: String {
    indexID
  }

  public init(
    indexID: String,
    asOf: Date,
    price: Double,
    closeHistory: [Double],
    cape: Double? = nil,
    trailingPE: Double? = nil,
    dividendYield: Double? = nil,
    tenYearYield: Double? = nil,
    tenYearYieldPrior: Double? = nil,
    provenance: DataProvenance
  ) {
    self.indexID = indexID
    self.asOf = asOf
    self.price = price
    self.closeHistory = closeHistory
    self.cape = cape
    self.trailingPE = trailingPE
    self.dividendYield = dividendYield
    self.tenYearYield = tenYearYield
    self.tenYearYieldPrior = tenYearYieldPrior
    self.provenance = provenance
  }
}

public extension IndexSnapshot {
  /// The 200-day moving average, or `nil` when there isn't a full 200-session window. Requiring the full
  /// window keeps the trend factor honest: with thin history the factor is omitted and the engine
  /// renormalizes the remaining weights, rather than scoring a trend against a partial average.
  var movingAverage200: Double? {
    guard closeHistory.count >= 200 else { return nil }
    let window = closeHistory.suffix(200)
    return window.reduce(0, +) / Double(window.count)
  }

  /// Earnings yield (1 / PE) using CAPE when available, otherwise trailing PE. The basis of the equity
  /// risk premium factor.
  var earningsYield: Double? {
    if let cape, cape > 0 { return 1 / cape }
    if let trailingPE, trailingPE > 0 { return 1 / trailingPE }
    return nil
  }
}
