import Foundation

/// The geographic / market region an index belongs to. Used for grouping and editorial flavor.
public enum Region: String, Codable, Sendable, Hashable, CaseIterable {
  case unitedStates
  case china
  case hongKong
  case japan
  case unitedKingdom
  case germany
  case india
  case europe

  public var displayName: String {
    switch self {
    case .unitedStates: String(localized: "United States", bundle: .module)
    case .china: String(localized: "China", bundle: .module)
    case .hongKong: String(localized: "Hong Kong", bundle: .module)
    case .japan: String(localized: "Japan", bundle: .module)
    case .unitedKingdom: String(localized: "United Kingdom", bundle: .module)
    case .germany: String(localized: "Germany", bundle: .module)
    case .india: String(localized: "India", bundle: .module)
    case .europe: String(localized: "Europe", bundle: .module)
    }
  }

  /// A small flag glyph for editorial use in lists and widgets.
  public var flag: String {
    switch self {
    case .unitedStates: "🇺🇸"
    case .china: "🇨🇳"
    case .hongKong: "🇭🇰"
    case .japan: "🇯🇵"
    case .unitedKingdom: "🇬🇧"
    case .germany: "🇩🇪"
    case .india: "🇮🇳"
    case .europe: "🇪🇺"
    }
  }
}

/// Long-run valuation anchors for an index, used by the engine to normalize the *current* CAPE / PE
/// into a comparable cheapness score. These are stable, illustrative reference statistics — documented
/// in `docs/CONTRACTS.md` — not live data. Keeping them on the index (not the snapshot) is what lets the
/// engine say "cheap relative to its own history" reproducibly.
public struct ValuationReference: Codable, Sendable, Hashable {
  public var capeMean: Double
  public var capeStandardDeviation: Double
  public var peMean: Double
  public var peStandardDeviation: Double

  public init(capeMean: Double, capeStandardDeviation: Double, peMean: Double, peStandardDeviation: Double) {
    self.capeMean = capeMean
    self.capeStandardDeviation = capeStandardDeviation
    self.peMean = peMean
    self.peStandardDeviation = peStandardDeviation
  }
}

/// The identity of a tracked market index. This is stable domain data — the universe Meridian ranks.
/// Time-varying observations (price, current CAPE, yields) live in `IndexSnapshot`, keyed by `id`.
public struct MarketIndex: Codable, Sendable, Hashable, Identifiable {
  /// Stable identifier, e.g. `"spx"`. Used as the join key to snapshots and seed data.
  public let id: String
  /// Display ticker, e.g. `"S&P 500"` short symbol like `"SPX"`.
  public let symbol: String
  /// Full display name, e.g. `"S&P 500"`.
  public let name: String
  /// Compact name for tight UI (widgets, chips), e.g. `"S&P 500"`.
  public let shortName: String
  public let region: Region
  /// ISO 4217 currency code the index is quoted in, e.g. `"USD"`.
  public let currency: String
  public let valuationReference: ValuationReference

  public init(
    id: String,
    symbol: String,
    name: String,
    shortName: String,
    region: Region,
    currency: String,
    valuationReference: ValuationReference
  ) {
    self.id = id
    self.symbol = symbol
    self.name = name
    self.shortName = shortName
    self.region = region
    self.currency = currency
    self.valuationReference = valuationReference
  }
}

public extension MarketIndex {
  /// The canonical universe of ~10 global core indices Meridian ranks. Reference valuation anchors are
  /// illustrative long-run values (see `docs/CONTRACTS.md`); current observations come from snapshots.
  static let catalog: [MarketIndex] = [
    MarketIndex(
      id: "spx", symbol: "SPX", name: "S&P 500", shortName: "S&P 500",
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 27, capeStandardDeviation: 6, peMean: 19, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "ndx", symbol: "NDX", name: "Nasdaq 100", shortName: "Nasdaq 100",
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 30, capeStandardDeviation: 8, peMean: 26, peStandardDeviation: 6)
    ),
    MarketIndex(
      id: "dji", symbol: "DJI", name: "Dow Jones Industrial Average", shortName: "Dow Jones",
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 22, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 3.5)
    ),
    MarketIndex(
      id: "csi300", symbol: "CSI300", name: "CSI 300", shortName: "CSI 300",
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 13, capeStandardDeviation: 3, peMean: 13, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "hsi", symbol: "HSI", name: "Hang Seng Index", shortName: "Hang Seng",
      region: .hongKong, currency: "HKD",
      valuationReference: .init(capeMean: 12, capeStandardDeviation: 3.5, peMean: 11, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "n225", symbol: "N225", name: "Nikkei 225", shortName: "Nikkei 225",
      region: .japan, currency: "JPY",
      valuationReference: .init(capeMean: 24, capeStandardDeviation: 7, peMean: 18, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "ftse", symbol: "FTSE", name: "FTSE 100", shortName: "FTSE 100",
      region: .unitedKingdom, currency: "GBP",
      valuationReference: .init(capeMean: 15, capeStandardDeviation: 3, peMean: 14, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "dax", symbol: "DAX", name: "DAX 40", shortName: "DAX",
      region: .germany, currency: "EUR",
      valuationReference: .init(capeMean: 18, capeStandardDeviation: 4, peMean: 15, peStandardDeviation: 3.5)
    ),
    MarketIndex(
      id: "nifty", symbol: "NIFTY", name: "Nifty 50", shortName: "Nifty 50",
      region: .india, currency: "INR",
      valuationReference: .init(capeMean: 24, capeStandardDeviation: 4, peMean: 22, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "stoxx", symbol: "SXXP", name: "STOXX Europe 600", shortName: "STOXX 600",
      region: .europe, currency: "EUR",
      valuationReference: .init(capeMean: 18, capeStandardDeviation: 4, peMean: 15, peStandardDeviation: 3)
    )
  ]

  /// Look up a catalog entry by id.
  static func named(_ id: String) -> MarketIndex? {
    catalog.first { $0.id == id }
  }
}
