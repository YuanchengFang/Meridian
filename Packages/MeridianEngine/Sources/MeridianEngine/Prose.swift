import Foundation
import MeridianModels

/// The template-based prose generator for the change explanation (`docs/CONTRACTS.md` §4.4). No AI: every
/// sentence is assembled from the same numbers the bars show, so the copy is reproducible and honest.
enum Prose {
  /// The full paragraph for a `ChangeExplanation`.
  static func summary(
    changed: Bool,
    fromName: String,
    toName: String,
    leadingFactor: FactorScore?,
    leadingDriver: FactorDelta?,
    conviction: Conviction,
    margin: Double,
    risks: [RiskFlag]
  ) -> String {
    let convictionText = convictionClause(conviction, margin: margin)
    let driver = driverClause(leadingDriver)
    let risk = riskClause(risks)
    if changed {
      return String(
        localized: "This afternoon Meridian switches from **\(fromName)** to **\(toName)**, driven mainly by \(driver). \(convictionText)\(risk)",
        bundle: .module
      )
    } else {
      let leading = leadingFactorClause(leadingFactor)
      return String(
        localized: "Meridian still favours **\(toName)** this afternoon — \(leading). \(convictionText)",
        bundle: .module
      )
    }
  }

  /// A phrase describing why the winner leads, from its strongest factor.
  static func leadingFactorClause(_ factor: FactorScore?) -> String {
    guard let factor else { return String(localized: "it leads on the blend of factors", bundle: .module) }
    switch factor.kind {
    case .valuation: return String(
        localized: "its valuation remains the cheapest of the field",
        bundle: .module
      )
    case .riskPremium: return String(
        localized: "its risk premium over bonds stays the widest of the field",
        bundle: .module
      )
    case .trend: return String(localized: "its price trend is the healthiest of the field", bundle: .module)
    case .income: return String(
        localized: "its dividend yield is the most generous of the field",
        bundle: .module
      )
    case .macro: return String(localized: "the local rate backdrop favours it most", bundle: .module)
    }
  }

  /// A phrase naming the driving factor and the direction it moved the swap.
  static func driverClause(_ driver: FactorDelta?) -> String {
    guard let driver else { return String(localized: "a shift across several factors", bundle: .module) }
    let strengthened = driver.swingContribution >= 0
    switch driver.kind {
    case .valuation:
      return strengthened
        ? String(
          localized: "a cheaper valuation, with its CAPE easing back toward its long-run average",
          bundle: .module
        )
        : String(localized: "a richer valuation", bundle: .module)
    case .riskPremium:
      return strengthened
        ? String(
          localized: "a stronger risk premium as its earnings yield widened over bonds",
          bundle: .module
        )
        : String(
          localized: "a thinner risk premium as its earnings yield narrowed versus bonds",
          bundle: .module
        )
    case .trend:
      return strengthened
        ? String(localized: "a firmer price trend back toward its 200-day average", bundle: .module)
        : String(localized: "a softer price trend away from its 200-day average", bundle: .module)
    case .income:
      return strengthened
        ? String(localized: "a more generous dividend yield", bundle: .module)
        : String(localized: "a slimmer dividend yield", bundle: .module)
    case .macro:
      return strengthened
        ? String(localized: "a friendlier rate backdrop as local yields eased", bundle: .module)
        : String(localized: "a tougher rate backdrop as local yields rose", bundle: .module)
    }
  }

  /// "Conviction is {high|moderate|low} ({m.m} points ahead of the runner-up)."
  static func convictionClause(_ conviction: Conviction, margin: Double) -> String {
    let points = (margin * 100).formatted(
      .number.precision(.fractionLength(1)).locale(Locale(identifier: "en_US_POSIX"))
    )
    let word = switch conviction {
    case .high: String(localized: "high", bundle: .module)
    case .moderate: String(localized: "moderate", bundle: .module)
    case .low: String(localized: "low", bundle: .module)
    }
    return String(
      localized: "Conviction is \(word) (\(points) points ahead of the runner-up).",
      bundle: .module
    )
  }

  /// " Watch: {risk titles joined with '; '}." — or "" when there are no risks. Note the leading space.
  static func riskClause(_ risks: [RiskFlag]) -> String {
    guard !risks.isEmpty else { return "" }
    let titles = risks.map(\.title).joined(separator: "; ")
    return String(localized: " Watch: \(titles).", bundle: .module)
  }
}
