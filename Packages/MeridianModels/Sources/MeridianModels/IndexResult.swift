import Foundation

/// The scored outcome for a single index within one run: its composite attractiveness, the per-factor
/// breakdown that produced it, its rank, and the data provenance behind it. Fully reconstructable from the
/// snapshot + the engine — nothing here is opaque.
public struct IndexResult: Codable, Sendable, Hashable, Identifiable {
  public let indexID: String
  /// Composite Buy Attractiveness Score in `0...1`. Weighted sum of available factor scores.
  public let attractiveness: Double
  /// The per-factor breakdown, in `FactorKind.allCases` order, for factors that had data.
  public let factors: [FactorScore]
  /// 1-based rank within the run (1 = most attractive). Assigned by the engine after sorting.
  public let rank: Int
  /// Worst provenance among the inputs used (live > cached > seed), surfaced for confidence/risk.
  public let provenance: DataProvenance

  public var id: String {
    indexID
  }

  public init(
    indexID: String,
    attractiveness: Double,
    factors: [FactorScore],
    rank: Int,
    provenance: DataProvenance
  ) {
    self.indexID = indexID
    self.attractiveness = attractiveness
    self.factors = factors
    self.rank = rank
    self.provenance = provenance
  }

  /// Convenience lookup of a particular factor's score.
  public func factor(_ kind: FactorKind) -> FactorScore? {
    factors.first { $0.kind == kind }
  }

  /// The single strongest factor (largest contribution), for headline copy.
  public var leadingFactor: FactorScore? {
    factors.max { $0.contribution < $1.contribution }
  }

  /// The weakest factor (lowest value among available factors).
  public var weakestFactor: FactorScore? {
    factors.min { $0.value < $1.value }
  }

  /// How many of the available factors score above 0.5 (the neutral midpoint).
  public var strongFactorCount: Int {
    factors.count(where: { $0.value > 0.5 })
  }
}
