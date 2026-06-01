import Foundation

/// The five transparent factors that compose the Buy Attractiveness Score. Order is the editorial order
/// Meridian presents them in: valuation first, macro last — "from valuation up to the macro picture."
public enum FactorKind: String, Codable, Sendable, Hashable, CaseIterable, Identifiable {
  /// Cheapness vs the index's own long-run CAPE/PE (z-score → logistic).
  case valuation
  /// Equity risk premium: earnings yield minus the local 10-year sovereign yield.
  case riskPremium
  /// Health of the price trend relative to its 200-day moving average.
  case trend
  /// Dividend income cushion.
  case income
  /// Macro overlay: direction of local 10-year yields (falling = tailwind).
  case macro

  public var id: String {
    rawValue
  }

  /// The default weight in the composite score. Weights sum to 1.0 across all five factors and are
  /// renormalized over whichever factors have data. See `docs/CONTRACTS.md`.
  public var defaultWeight: Double {
    switch self {
    case .valuation: 0.35
    case .riskPremium: 0.25
    case .trend: 0.20
    case .income: 0.10
    case .macro: 0.10
    }
  }

  public var title: String {
    switch self {
    case .valuation: String(localized: "Valuation", bundle: .module)
    case .riskPremium: String(localized: "Risk Premium", bundle: .module)
    case .trend: String(localized: "Trend", bundle: .module)
    case .income: String(localized: "Income", bundle: .module)
    case .macro: String(localized: "Macro", bundle: .module)
    }
  }

  /// One-line description of what the factor measures, for the methodology screen.
  public var blurb: String {
    switch self {
    case .valuation: String(
        localized: "How cheap the index is versus its own long-run average.",
        bundle: .module
      )
    case .riskPremium: String(localized: "What equities yield over local government bonds.", bundle: .module)
    case .trend: String(
        localized: "Whether price is in a healthy uptrend, not stretched or falling.",
        bundle: .module
      )
    case .income: String(localized: "The dividend cushion you're paid to wait.", bundle: .module)
    case .macro: String(
        localized: "Whether local interest rates are a tailwind or a headwind.",
        bundle: .module
      )
    }
  }

  public var systemImage: String {
    switch self {
    case .valuation: "tag"
    case .riskPremium: "scalemass"
    case .trend: "chart.line.uptrend.xyaxis"
    case .income: "drop"
    case .macro: "globe"
    }
  }
}

/// A single factor's contribution to an index's score. `value` is the normalized factor score in `0...1`
/// (1 = most attractive). `weight` is the renormalized weight actually applied. `contribution` is
/// `value * weight` — the points this factor added to the composite. `detail` is a short, human sentence
/// explaining the number, so every score is self-documenting.
public struct FactorScore: Codable, Sendable, Hashable, Identifiable {
  public let kind: FactorKind
  public let value: Double
  public let weight: Double
  public let detail: String

  public var id: FactorKind {
    kind
  }

  public var contribution: Double {
    value * weight
  }

  public init(kind: FactorKind, value: Double, weight: Double, detail: String) {
    self.kind = kind
    self.value = value.clamped(to: 0 ... 1)
    self.weight = weight
    self.detail = detail
  }
}

public extension Comparable {
  /// Clamp a value into a closed range. Small shared helper used throughout the engine.
  func clamped(to range: ClosedRange<Self>) -> Self {
    min(max(self, range.lowerBound), range.upperBound)
  }
}
