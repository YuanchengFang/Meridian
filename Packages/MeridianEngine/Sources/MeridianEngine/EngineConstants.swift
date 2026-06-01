import Foundation
import MeridianModels

/// The single home for every tunable constant and threshold in the scoring path. Tests and
/// `docs/CONTRACTS.md` reference these names so the documentation and the code can never drift apart.
///
/// Nothing here reads the clock or touches I/O — the engine is a pure function of its inputs.
public enum EngineConstants {
  /// The default factor weights, mirroring `FactorKind.defaultWeight`. Sums to 1.0 across all five factors
  /// and is renormalized over whichever factors actually have data (see `docs/CONTRACTS.md` §3).
  public static let weights: [FactorKind: Double] = Dictionary(
    uniqueKeysWithValues: FactorKind.allCases.map { ($0, $0.defaultWeight) }
  )

  /// Equity risk premium that maps to a normalized score of 0.0 (−1%).
  public static let erpLow = -0.01
  /// Equity risk premium that maps to a normalized score of 1.0 (+6%).
  public static let erpHigh = 0.06

  /// The healthiest fractional distance above the 200-day average (~2%).
  public static let trendPeak = 0.02
  /// The width of the trend Gaussian — how forgiving the band around the peak is.
  public static let trendWidth = 0.12

  /// The dividend yield that earns a full income score (5%).
  public static let incomeFull = 0.05

  /// The slope that turns a change in the 10-year yield into a macro tailwind/headwind score.
  public static let macroSlope = 200.0

  /// Winner margin at or above which conviction is `high`.
  public static let convictionHighMargin = 0.08
  /// Winner margin at or above which conviction is `moderate` (below `convictionHighMargin`).
  public static let convictionModerateMargin = 0.03

  /// The logistic function `1 / (1 + e^(-x))`, used by the valuation and macro factors.
  public static func sigmoid(_ x: Double) -> Double {
    1 / (1 + exp(-x))
  }
}
