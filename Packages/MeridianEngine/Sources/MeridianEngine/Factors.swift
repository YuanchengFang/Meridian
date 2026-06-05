import Foundation
import MeridianModels

/// One factor's normalized value together with the short, self-documenting sentence shown beneath its bar.
/// A factor that lacks the data it needs returns `nil` and is omitted from the score (the remaining
/// weights are renormalized — see `RecommendationEngine`).
struct FactorComputation {
  let value: Double
  let detail: String
}

/// The five normalized factor computations from `docs/CONTRACTS.md` §2 plus their detail copy from §6.
/// Pure functions of an index's `ValuationReference` and a single `IndexSnapshot`; no clock, no I/O.
enum Factors {
  /// Dispatch to the computation for one factor kind, or `nil` when the snapshot omits the inputs.
  static func compute(_ kind: FactorKind, index: MarketIndex, snapshot: IndexSnapshot) -> FactorComputation? {
    switch kind {
    case .valuation: valuation(index: index, snapshot: snapshot)
    case .riskPremium: riskPremium(snapshot: snapshot)
    case .trend: trend(snapshot: snapshot)
    case .income: income(snapshot: snapshot)
    case .macro: macro(snapshot: snapshot)
    }
  }

  // MARK: - 2.1 Valuation

  /// Cheapness vs the index's own long-run average. Prefers CAPE, falls back to trailing PE.
  static func valuation(index: MarketIndex, snapshot: IndexSnapshot) -> FactorComputation? {
    let reference = index.valuationReference
    let z: Double
    let metricLabel: String
    let metricValue: Double
    if let cape = snapshot.cape, reference.capeStandardDeviation > 0 {
      z = (cape - reference.capeMean) / reference.capeStandardDeviation
      metricLabel = "CAPE"
      metricValue = cape
    } else if let pe = snapshot.trailingPE, reference.peStandardDeviation > 0 {
      z = (pe - reference.peMean) / reference.peStandardDeviation
      metricLabel = "PE"
      metricValue = pe
    } else {
      return nil
    }
    let value = EngineConstants.sigmoid(-z)
    let direction = z < 0
      ? String(localized: "below", bundle: .module)
      : String(localized: "above", bundle: .module)
    let assessment = z <= -0.5
      ? String(localized: "cheap", bundle: .module)
      : (z >= 0.5 ? String(localized: "rich", bundle: .module) : String(localized: "fair", bundle: .module))
    let metric = oneDecimal(metricValue)
    let sigma = oneDecimal(abs(z))
    let detail = String(
      localized: "\(metricLabel) \(metric) is \(sigma)σ \(direction) its long-run average — \(assessment).",
      bundle: .module
    )
    return FactorComputation(value: value, detail: detail)
  }

  // MARK: - 2.2 Risk Premium

  /// Equity earnings yield over the local 10-year sovereign yield.
  static func riskPremium(snapshot: IndexSnapshot) -> FactorComputation? {
    guard let earningsYield = snapshot.earningsYield, let bond = snapshot.tenYearYield else { return nil }
    let erp = earningsYield - bond
    let value = ((erp - EngineConstants.erpLow) / (EngineConstants.erpHigh - EngineConstants.erpLow))
      .clamped(to: 0 ... 1)
    let ey = oneDecimal(earningsYield * 100) + "%"
    let bd = oneDecimal(bond * 100) + "%"
    let rp = oneDecimal(erp * 100) + "%"
    let detail = String(
      localized: "Earnings yield \(ey) vs \(bd) bonds → a \(rp) risk premium.",
      bundle: .module
    )
    return FactorComputation(value: value, detail: detail)
  }

  // MARK: - 2.3 Trend

  /// Health of the price trend. Rewards trading just above the 200-day average; penalizes both a stretched
  /// extension and a falling knife below the average.
  static func trend(snapshot: IndexSnapshot) -> FactorComputation? {
    guard let ma = snapshot.movingAverage200, ma > 0 else { return nil }
    let ext = snapshot.price / ma - 1
    let shaped = (ext - EngineConstants.trendPeak) / EngineConstants.trendWidth
    let value = exp(-(shaped * shaped))
    let direction = ext >= 0
      ? String(localized: "above", bundle: .module)
      : String(localized: "below", bundle: .module)
    let assessment = if ext > EngineConstants.trendPeak + EngineConstants.trendWidth {
      String(localized: "stretched", bundle: .module)
    } else if ext < EngineConstants.trendPeak - EngineConstants.trendWidth {
      String(localized: "weak", bundle: .module)
    } else {
      String(localized: "healthy", bundle: .module)
    }
    let pct = oneDecimal(abs(ext) * 100) + "%"
    let detail = String(
      localized: "Trading \(pct) \(direction) its 200-day average — \(assessment).",
      bundle: .module
    )
    return FactorComputation(value: value, detail: detail)
  }

  // MARK: - 2.4 Income

  /// Dividend cushion.
  static func income(snapshot: IndexSnapshot) -> FactorComputation? {
    guard let dividendYield = snapshot.dividendYield, dividendYield > 0 else { return nil }
    let value = (dividendYield / EngineConstants.incomeFull).clamped(to: 0 ... 1)
    let dy = oneDecimal(dividendYield * 100) + "%"
    let detail = String(localized: "Pays a \(dy) dividend yield.", bundle: .module)
    return FactorComputation(value: value, detail: detail)
  }

  // MARK: - 2.5 Macro

  /// Direction of local 10-year yields. Falling yields are a tailwind for equities.
  static func macro(snapshot: IndexSnapshot) -> FactorComputation? {
    guard let yield = snapshot.tenYearYield, let prior = snapshot.tenYearYieldPrior else { return nil }
    let dRate = yield - prior
    let value = EngineConstants.sigmoid(-dRate * EngineConstants.macroSlope)
    let direction = dRate <= 0
      ? String(localized: "fell", bundle: .module)
      : String(localized: "rose", bundle: .module)
    let mood = dRate <= 0
      ? String(localized: "tailwind", bundle: .module)
      : String(localized: "headwind", bundle: .module)
    let basisPoints = String(Int((abs(dRate) * 10000).rounded()))
    let detail = String(
      localized: "Local 10-year yields \(direction) \(basisPoints)bp — a \(mood).",
      bundle: .module
    )
    return FactorComputation(value: value, detail: detail)
  }

  // MARK: - Formatting

  /// Render a number to one decimal place for the detail copy.
  /// Uses POSIX locale intentionally — financial figures always use '.' as decimal separator.
  private static func oneDecimal(_ x: Double) -> String {
    x.formatted(.number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US_POSIX")))
  }
}
