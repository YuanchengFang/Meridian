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
  /// The canonical universe of global core indices Meridian ranks. Reference valuation anchors are
  /// illustrative long-run values (see `docs/CONTRACTS.md`); current observations come from snapshots.
  static let catalog: [MarketIndex] = [
    MarketIndex(
      id: "spx", symbol: "SPX",
      name: String(localized: "S&P 500", bundle: .module),
      shortName: String(localized: "S&P 500", bundle: .module),
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 27, capeStandardDeviation: 6, peMean: 19, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "ndx", symbol: "NDX",
      name: String(localized: "Nasdaq 100", bundle: .module),
      shortName: String(localized: "Nasdaq 100", bundle: .module),
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 30, capeStandardDeviation: 8, peMean: 26, peStandardDeviation: 6)
    ),
    MarketIndex(
      id: "dji", symbol: "DJI",
      name: String(localized: "Dow Jones Industrial Average", bundle: .module),
      shortName: String(localized: "Dow Jones", bundle: .module),
      region: .unitedStates, currency: "USD",
      valuationReference: .init(capeMean: 22, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 3.5)
    ),
    MarketIndex(
      id: "csi300", symbol: "CSI300",
      name: String(localized: "CSI 300", bundle: .module),
      shortName: String(localized: "CSI 300", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 13, capeStandardDeviation: 3, peMean: 13, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "hsi", symbol: "HSI",
      name: String(localized: "Hang Seng Index", bundle: .module),
      shortName: String(localized: "Hang Seng", bundle: .module),
      region: .hongKong, currency: "HKD",
      valuationReference: .init(capeMean: 12, capeStandardDeviation: 3.5, peMean: 11, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "n225", symbol: "N225",
      name: String(localized: "Nikkei 225", bundle: .module),
      shortName: String(localized: "Nikkei 225", bundle: .module),
      region: .japan, currency: "JPY",
      valuationReference: .init(capeMean: 24, capeStandardDeviation: 7, peMean: 18, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "ftse", symbol: "FTSE",
      name: String(localized: "FTSE 100", bundle: .module),
      shortName: String(localized: "FTSE 100", bundle: .module),
      region: .unitedKingdom, currency: "GBP",
      valuationReference: .init(capeMean: 15, capeStandardDeviation: 3, peMean: 14, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "dax", symbol: "DAX",
      name: String(localized: "DAX 40", bundle: .module),
      shortName: String(localized: "DAX 40", bundle: .module),
      region: .germany, currency: "EUR",
      valuationReference: .init(capeMean: 18, capeStandardDeviation: 4, peMean: 15, peStandardDeviation: 3.5)
    ),
    MarketIndex(
      id: "nifty", symbol: "NIFTY",
      name: String(localized: "Nifty 50", bundle: .module),
      shortName: String(localized: "Nifty 50", bundle: .module),
      region: .india, currency: "INR",
      valuationReference: .init(capeMean: 24, capeStandardDeviation: 4, peMean: 22, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "stoxx", symbol: "SXXP",
      name: String(localized: "STOXX Europe 600", bundle: .module),
      shortName: String(localized: "STOXX 600", bundle: .module),
      region: .europe, currency: "EUR",
      valuationReference: .init(capeMean: 18, capeStandardDeviation: 4, peMean: 15, peStandardDeviation: 3)
    ),
    MarketIndex(
      id: "sse", symbol: "SSE",
      name: String(localized: "SSE Composite", bundle: .module),
      shortName: String(localized: "SSE Composite short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 14, capeStandardDeviation: 4, peMean: 14, peStandardDeviation: 4)
    ),
    MarketIndex(
      id: "szse", symbol: "SZSE",
      name: String(localized: "SZSE Component", bundle: .module),
      shortName: String(localized: "SZSE Component short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 25, capeStandardDeviation: 8, peMean: 25, peStandardDeviation: 8)
    ),
    MarketIndex(
      id: "chinext", symbol: "ChiNext",
      name: String(localized: "ChiNext Index", bundle: .module),
      shortName: String(localized: "ChiNext short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 40, capeStandardDeviation: 12, peMean: 35, peStandardDeviation: 10)
    ),
    MarketIndex(
      id: "sse50", symbol: "SSE50",
      name: String(localized: "SSE 50", bundle: .module),
      shortName: String(localized: "SSE 50 short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 11, capeStandardDeviation: 3, peMean: 10, peStandardDeviation: 2.5)
    ),
    MarketIndex(
      id: "csi500", symbol: "CSI500",
      name: String(localized: "CSI 500", bundle: .module),
      shortName: String(localized: "CSI 500 short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 28, capeStandardDeviation: 8, peMean: 25, peStandardDeviation: 7)
    ),
    MarketIndex(
      id: "cni2000", symbol: "CNI2000",
      name: String(localized: "CNI 2000", bundle: .module),
      shortName: String(localized: "CNI 2000 short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 35, capeStandardDeviation: 10, peMean: 32, peStandardDeviation: 9)
    ),
    MarketIndex(
      id: "csinewenergy", symbol: "CSINE",
      name: String(localized: "CSI New Energy", bundle: .module),
      shortName: String(localized: "CSI New Energy short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 30, capeStandardDeviation: 10, peMean: 28, peStandardDeviation: 8)
    ),
    MarketIndex(
      id: "goldetf", symbol: "AU",
      name: String(localized: "Gold ETF", bundle: .module),
      shortName: String(localized: "Gold ETF short", bundle: .module),
      region: .china, currency: "CNY",
      valuationReference: .init(capeMean: 0, capeStandardDeviation: 1, peMean: 0, peStandardDeviation: 1)
    )
  ]

  /// Look up a catalog entry by id.
  static func named(_ id: String) -> MarketIndex? {
    catalog.first { $0.id == id }
  }
}
