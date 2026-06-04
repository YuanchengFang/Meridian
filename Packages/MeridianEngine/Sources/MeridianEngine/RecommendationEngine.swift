import Foundation
import MeridianModels

/// The pure, deterministic scoring and change-attribution engine. Implements `docs/CONTRACTS.md` §2–4
/// exactly. No `Date()` reads inside formulas, no I/O — every number is a function of the inputs, so the
/// recommendation is fully reproducible and unit-testable.
public enum RecommendationEngine {
  // MARK: - Scoring one index (§2–3)

  /// Score one index against its snapshot. `rank` in the returned result is a placeholder (0); ranking is
  /// assigned by `recommend`. Factors lacking data are omitted and the remaining weights are renormalized.
  public static func score(index: MarketIndex, snapshot: IndexSnapshot) -> IndexResult {
    var computed: [(kind: FactorKind, computation: FactorComputation)] = []
    for kind in FactorKind.allCases {
      if let computation = Factors.compute(kind, index: index, snapshot: snapshot) {
        computed.append((kind, computation))
      }
    }

    // Renormalize the default weights over the factors that actually have data (§3).
    let availableWeight = computed.reduce(0.0) { $0 + $1.kind.defaultWeight }

    var factors: [FactorScore] = []
    var attractiveness = 0.0
    for entry in computed {
      let weight = availableWeight > 0 ? entry.kind.defaultWeight / availableWeight : 0
      let factor = FactorScore(
        kind: entry.kind,
        value: entry.computation.value,
        weight: weight,
        detail: entry.computation.detail
      )
      factors.append(factor)
      attractiveness += factor.contribution
    }

    return IndexResult(
      indexID: index.id,
      attractiveness: attractiveness,
      factors: factors,
      rank: 0,
      provenance: snapshot.provenance
    )
  }

  // MARK: - Full run (§3)

  /// Score every index that has a matching snapshot, rank per §3, and return a `Recommendation` with no
  /// change explanation. `date` is start-of-day; `generatedAt` is the run time. Both are passed in — the
  /// engine never reads the clock itself.
  public static func recommend(
    date: Date, session: RunSession, generatedAt: Date,
    indices: [MarketIndex], snapshots: [IndexSnapshot]
  ) -> Recommendation {
    let snapshotsByID = Dictionary(
      snapshots.map { ($0.indexID, $0) },
      uniquingKeysWith: { first, _ in first }
    )

    let scored = indices.compactMap { index -> IndexResult? in
      guard let snapshot = snapshotsByID[index.id] else { return nil }
      return score(index: index, snapshot: snapshot)
    }

    let ranked = rank(scored)
    return Recommendation(
      id: UUID(),
      date: date,
      session: session,
      generatedAt: generatedAt,
      ranked: ranked,
      winnerID: ranked.first?.indexID ?? "",
      changeExplanation: nil
    )
  }

  /// Deterministic ranking (§3): attractiveness desc, then `value_valuation` desc, then `indexID` asc.
  /// Reassigns the 1-based `rank` on each returned result. When valuation is unavailable for an index,
  /// it sorts after all indices that have a valuation score (sentinel -1 < any real 0...1 value).
  static func rank(_ results: [IndexResult]) -> [IndexResult] {
    let sorted = results.sorted { lhs, rhs in
      if lhs.attractiveness != rhs.attractiveness {
        return lhs.attractiveness > rhs.attractiveness
      }
      let lv = lhs.factor(.valuation)?.value ?? -1
      let rv = rhs.factor(.valuation)?.value ?? -1
      if lv != rv {
        return lv > rv
      }
      return lhs.indexID < rhs.indexID
    }
    return sorted.enumerated().map { offset, result in
      IndexResult(
        indexID: result.indexID,
        attractiveness: result.attractiveness,
        factors: result.factors,
        rank: offset + 1,
        provenance: result.provenance
      )
    }
  }

  // MARK: - Change engine (§4)

  /// Compare two same-day runs and build the change explanation. `morningSnapshots` / `afternoonSnapshots`
  /// are keyed by `indexID` and used for trend-break detection.
  public static func explainChange(
    morning: Recommendation, afternoon: Recommendation,
    indices: [MarketIndex],
    morningSnapshots: [String: IndexSnapshot],
    afternoonSnapshots: [String: IndexSnapshot]
  ) -> ChangeExplanation {
    let oldW = morning.winnerID
    let newW = afternoon.winnerID
    let changed = oldW != newW

    // Per-factor swing attribution (§4.1). Always built for all five factors; `drivers` filters/sorts it.
    var deltas: [FactorDelta] = []
    for kind in FactorKind.allCases {
      let beforeNew = value(morning, newW, kind)
      let afterNew = value(afternoon, newW, kind)
      let beforeOld = value(morning, oldW, kind)
      let afterOld = value(afternoon, oldW, kind)

      // A factor missing in either run for a side contributes 0 for that side.
      let newSide = (afterNew != nil && beforeNew != nil) ? (afterNew! - beforeNew!) : 0
      let oldSide = (afterOld != nil && beforeOld != nil) ? (afterOld! - beforeOld!) : 0
      let weight = afternoon.ranked.first { $0.indexID == newW }?.factor(kind)?.weight ?? 0
      let swing = weight * (newSide - oldSide)

      deltas.append(FactorDelta(
        kind: kind,
        before: beforeNew ?? 0,
        after: afterNew ?? 0,
        swingContribution: swing
      ))
    }

    let drivers: [FactorDelta] = changed
      ? deltas
      .filter { abs($0.swingContribution) > 1e-6 }
      .sorted { abs($0.swingContribution) > abs($1.swingContribution) }
      : []

    // Conviction (§4.2): from the afternoon margin, downgraded one notch when a transient factor leads.
    let margin = afternoon.winnerMargin
    var conviction = baseConviction(margin: margin)
    if changed, let lead = drivers.first, lead.kind == .trend || lead.kind == .macro {
      conviction = conviction.downgraded
    }

    // Risk flags (§4.3), evaluated in the documented order.
    let risks = riskFlags(
      changed: changed,
      margin: margin,
      deltas: deltas,
      morning: morning,
      afternoon: afternoon,
      newW: newW,
      oldW: oldW,
      morningSnapshots: morningSnapshots,
      afternoonSnapshots: afternoonSnapshots
    )

    // Prose (§4.4).
    let winnerFactor = afternoon.ranked.first { $0.indexID == newW }?.leadingFactor
    let summary = Prose.summary(
      changed: changed,
      fromName: name(of: oldW, in: indices),
      toName: name(of: newW, in: indices),
      leadingFactor: winnerFactor,
      leadingDriver: drivers.first,
      conviction: conviction,
      margin: margin,
      risks: risks
    )

    return ChangeExplanation(
      changed: changed,
      fromIndexID: changed ? oldW : newW,
      toIndexID: newW,
      drivers: drivers,
      conviction: conviction,
      risks: risks,
      summary: summary
    )
  }

  // MARK: - Change helpers

  private static func baseConviction(margin: Double) -> Conviction {
    if margin >= EngineConstants.convictionHighMargin { return .high }
    if margin >= EngineConstants.convictionModerateMargin { return .moderate }
    return .low
  }

  private static func riskFlags(
    changed: Bool,
    margin: Double,
    deltas: [FactorDelta],
    morning: Recommendation,
    afternoon: Recommendation,
    newW: String,
    oldW: String,
    morningSnapshots: [String: IndexSnapshot],
    afternoonSnapshots: [String: IndexSnapshot]
  ) -> [RiskFlag] {
    var risks: [RiskFlag] = []

    // .narrowMargin
    if margin < EngineConstants.convictionModerateMargin {
      risks.append(.narrowMargin)
    }

    // .intradayNoise — trend dominates the positive swing.
    if changed {
      let trendSwing = deltas.first { $0.kind == .trend }?.swingContribution ?? 0
      let positiveSum = deltas.reduce(0.0) { $0 + max(0, $1.swingContribution) }
      if positiveSum > 0, max(0, trendSwing) / positiveSum > 0.5 {
        risks.append(.intradayNoise)
      }
    }

    // .trendBreak — the new winner crossed below its 200-day average between runs.
    if let pm = afternoonSnapshots[newW], let am = morningSnapshots[newW],
       let pmMA = pm.movingAverage200, let amMA = am.movingAverage200,
       pm.price < pmMA, am.price >= amMA {
      risks.append(.trendBreak)
    }

    // .valuationUnchanged — the pick flipped yet valuation barely moved for either index. A missing
    // valuation on a side is treated as a zero move for that side.
    if changed {
      let newDiff = valuationMove(morning: morning, afternoon: afternoon, id: newW)
      let oldDiff = valuationMove(morning: morning, afternoon: afternoon, id: oldW)
      if newDiff < 0.005, oldDiff < 0.005 {
        risks.append(.valuationUnchanged)
      }
    }

    // .staleData — the afternoon winner did not come from a fresh fetch.
    if let winner = afternoon.winner, winner.provenance != .live {
      risks.append(.staleData)
    }

    return risks
  }

  /// |afternoon value_valuation − morning value_valuation| for an index, or 0 if either is missing.
  private static func valuationMove(
    morning: Recommendation,
    afternoon: Recommendation,
    id: String
  ) -> Double {
    guard let before = value(morning, id, .valuation), let after = value(afternoon, id, .valuation) else {
      return 0
    }
    return abs(after - before)
  }

  // MARK: - Value lookup

  /// The normalized score of `kind` for `indexID` in a run, or `nil` if the factor was unavailable.
  static func value(_ recommendation: Recommendation, _ indexID: String, _ kind: FactorKind) -> Double? {
    recommendation.ranked.first { $0.indexID == indexID }?.factor(kind)?.value
  }

  private static func name(of id: String, in indices: [MarketIndex]) -> String {
    indices.first { $0.id == id }?.name ?? id
  }
}

private extension Conviction {
  /// One notch down, never below `low`.
  var downgraded: Conviction {
    switch self {
    case .high: .moderate
    case .moderate: .low
    case .low: .low
    }
  }
}
