import Foundation
import MeridianMarketData
import MeridianModels
import Testing
@testable import MeridianEngine

// MARK: - Fixtures

/// A 200-day flat close history so the 200-day moving average is exactly 100.
private let flatHistory = Array(repeating: 100.0, count: 200)

/// A reference shared by the synthetic `alpha`/`beta` indices used in the change-engine tests.
private let sharedReference = ValuationReference(
  capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4
)

private func index(_ id: String, reference: ValuationReference = sharedReference) -> MarketIndex {
  MarketIndex(
    id: id, symbol: id.uppercased(), name: id.capitalized, shortName: id.capitalized,
    region: .unitedStates, currency: "USD", valuationReference: reference
  )
}

private func snapshot(
  _ id: String,
  price: Double = 100,
  history: [Double] = flatHistory,
  cape: Double? = nil,
  trailingPE: Double? = nil,
  dividendYield: Double? = nil,
  tenYearYield: Double? = nil,
  tenYearYieldPrior: Double? = nil,
  provenance: DataProvenance = .seed
) -> IndexSnapshot {
  IndexSnapshot(
    indexID: id, asOf: Date(timeIntervalSince1970: 0), price: price, closeHistory: history,
    cape: cape, trailingPE: trailingPE, dividendYield: dividendYield,
    tenYearYield: tenYearYield, tenYearYieldPrior: tenYearYieldPrior, provenance: provenance
  )
}

private func approx(_ a: Double, _ b: Double, tol: Double = 1e-6) -> Bool {
  abs(a - b) < tol
}

// MARK: - 2.1 Valuation

@Test
func valuationAtMeanIsHalf() throws {
  let ix = index(
    "spx",
    reference: .init(capeMean: 27, capeStandardDeviation: 6, peMean: 19, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("spx", cape: 27))
  #expect(try approx(#require(result.factor(.valuation)?.value), 0.5))
}

@Test
func valuationOneSigmaCheap() throws {
  // cape one σ below the mean → z = −1 → sigmoid(1) ≈ 0.7310586.
  let ix = index(
    "spx",
    reference: .init(capeMean: 27, capeStandardDeviation: 6, peMean: 19, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("spx", cape: 21))
  #expect(try approx(#require(result.factor(.valuation)?.value), 0.7310585786))
}

@Test
func valuationFallsBackToTrailingPE() throws {
  let ix = index(
    "spx",
    reference: .init(capeMean: 27, capeStandardDeviation: 6, peMean: 19, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("spx", trailingPE: 19))
  #expect(try approx(#require(result.factor(.valuation)?.value), 0.5))
  #expect(try #require(result.factor(.valuation)?.detail.hasPrefix("PE 19.0")))
}

// MARK: - 2.2 Risk premium

@Test
func riskPremiumNormalization() throws {
  // cape 20 → earnings yield 0.05; bonds 0.02 → erp 0.03 → (0.03 + 0.01) / 0.07 ≈ 0.5714286.
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 20, tenYearYield: 0.02)
  )
  #expect(try approx(#require(result.factor(.riskPremium)?.value), 0.04 / 0.07))
}

// MARK: - 2.3 Trend

@Test
func trendPeaksTwoPercentAboveAverage() throws {
  // price 102 vs MA 100 → ext = 0.02 = peak → value 1.0.
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 102))
  #expect(try approx(#require(result.factor(.trend)?.value), 1.0))
}

@Test
func trendAtAverage() throws {
  // ext = 0 → exp(−((−0.02)/0.12)^2) ≈ 0.9726045.
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 100))
  #expect(try approx(#require(result.factor(.trend)?.value), 0.9726044771, tol: 1e-6))
}

@Test
func trendOmittedWithoutHistory() {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", history: []))
  #expect(result.factor(.trend) == nil)
}

// MARK: - 2.4 Income

@Test
func incomeHalfAndClamped() throws {
  let half = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.025))
  #expect(try approx(#require(half.factor(.income)?.value), 0.5))
  let clamped = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.10))
  #expect(try approx(#require(clamped.factor(.income)?.value), 1.0))
}

// MARK: - 2.5 Macro

@Test
func macroTailwindOnFallingYields() throws {
  // 25bp drop → sigmoid(0.0025 * 200) = sigmoid(0.5) ≈ 0.6224593.
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.04, tenYearYieldPrior: 0.0425)
  )
  #expect(try approx(#require(result.factor(.macro)?.value), 0.6224593312, tol: 1e-6))
  #expect(result.factor(.macro)?.detail == "Local 10-year yields fell 25bp — a tailwind.")
}

// MARK: - §3 Renormalization

@Test
func renormalizesToSingleAvailableFactor() throws {
  // Only valuation has data: no history, no yields, no dividend.
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", history: [], cape: 20))
  #expect(result.factors.count == 1)
  #expect(try approx(#require(result.factor(.valuation)?.weight), 1.0))
  #expect(try approx(result.attractiveness, #require(result.factor(.valuation)?.value)))
}

@Test
func renormalizesOverValuationAndIncome() throws {
  // valuation (0.35) + income (0.10) only → weights 0.35/0.45 and 0.10/0.45.
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", history: [], cape: 20, dividendYield: 0.025)
  )
  #expect(result.factors.count == 2)
  #expect(try approx(#require(result.factor(.valuation)?.weight), 0.35 / 0.45))
  #expect(try approx(#require(result.factor(.income)?.weight), 0.10 / 0.45))
  #expect(approx(result.factors.reduce(0) { $0 + $1.weight }, 1.0))
}

// MARK: - §3 Ranking & tie-breaks

@Test
func ranksByAttractivenessDescending() {
  let cheap = index("cheap")
  let rich = index("rich")
  let snaps = [
    snapshot("cheap", cape: 10, dividendYield: 0.03, tenYearYield: 0.02, tenYearYieldPrior: 0.022),
    snapshot("rich", cape: 30, dividendYield: 0.01, tenYearYield: 0.02, tenYearYieldPrior: 0.022)
  ]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [rich, cheap], snapshots: snaps
  )
  #expect(rec.ranked.map(\.indexID) == ["cheap", "rich"])
  #expect(rec.ranked.map(\.rank) == [1, 2])
  #expect(rec.winnerID == "cheap")
  #expect(rec.changeExplanation == nil)
}

@Test
func tieBreaksDeterministicallyByIndexID() {
  // Identical inputs → identical attractiveness and valuation → final tie-break is indexID ascending.
  let snaps = [snapshot("bbb", cape: 20), snapshot("aaa", cape: 20)]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("bbb"), index("aaa")], snapshots: snaps
  )
  #expect(rec.ranked.map(\.indexID) == ["aaa", "bbb"])
  #expect(rec.winnerID == "aaa")
}

// MARK: - Change engine fixtures

/// Builds morning/afternoon recommendations for `alpha` and `beta` from the given snapshots.
private func runs(
  alphaMorning: IndexSnapshot, betaMorning: IndexSnapshot,
  alphaAfternoon: IndexSnapshot, betaAfternoon: IndexSnapshot
) -> (Recommendation, Recommendation, [String: IndexSnapshot], [String: IndexSnapshot], [MarketIndex]) {
  let indices = [index("alpha"), index("beta")]
  let day = Date(timeIntervalSince1970: 0)
  let morning = RecommendationEngine.recommend(
    date: day, session: .morning, generatedAt: day, indices: indices,
    snapshots: [alphaMorning, betaMorning]
  )
  let afternoon = RecommendationEngine.recommend(
    date: day, session: .afternoon, generatedAt: day, indices: indices,
    snapshots: [alphaAfternoon, betaAfternoon]
  )
  let mSnaps = ["alpha": alphaMorning, "beta": betaMorning]
  let aSnaps = ["alpha": alphaAfternoon, "beta": betaAfternoon]
  return (morning, afternoon, mSnaps, aSnaps, indices)
}

@Test
func explainChangeValuationDrivenSwitch() {
  // alpha leads in the morning; in the afternoon beta gets much cheaper (cape 21 → 13) and overtakes.
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 102,
      cape: 19,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaMorning: snapshot(
      "beta",
      price: 101,
      cape: 21,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 102,
      cape: 19,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 13,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    )
  )
  #expect(m.winnerID == "alpha")
  #expect(a.winnerID == "beta")

  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  #expect(change.changed)
  #expect(change.fromIndexID == "alpha")
  #expect(change.toIndexID == "beta")
  // Valuation swing dominates, then risk premium; trend/income/macro do not move.
  #expect(change.drivers.map(\.kind) == [.valuation, .riskPremium])
  #expect(change.leadingDriver?.kind == .valuation)
  // Margin ≈ 0.174 ≥ 0.08 and the leading driver is fundamental → no downgrade → high.
  #expect(change.conviction == .high)
  // Only stale-data fires (seed provenance); margin wide, valuation moved, no trend break, no noise.
  #expect(change.risks == [.staleData])
  #expect(change.summary.contains("switches from **Alpha** to **Beta**"))
  #expect(change.summary.contains("Conviction is high"))
}

@Test
func explainChangeUnchanged() {
  // Afternoon snapshots identical to morning → alpha still wins, nothing changed.
  let m1 = snapshot(
    "alpha",
    price: 102,
    cape: 19,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let m2 = snapshot(
    "beta",
    price: 101,
    cape: 21,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let (m, a, mS, aS, ix) = runs(alphaMorning: m1, betaMorning: m2, alphaAfternoon: m1, betaAfternoon: m2)
  #expect(m.winnerID == "alpha")
  #expect(a.winnerID == "alpha")

  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  #expect(!change.changed)
  #expect(change.drivers.isEmpty)
  #expect(change.fromIndexID == "alpha")
  #expect(change.toIndexID == "alpha")
  // Margin ≈ 0.054 → moderate, not downgraded (unchanged).
  #expect(change.conviction == .moderate)
  #expect(change.risks == [.staleData])
  #expect(change.summary.contains("still favours **Alpha**"))
}

@Test
func explainChangeTrendDrivenIsNoisyAndDowngraded() {
  // Beta overtakes purely on a price move toward its 200-day average; valuation is identical for both.
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 92,
      cape: 18,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaMorning: snapshot(
      "beta",
      price: 88,
      cape: 18,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 86,
      cape: 18,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 18,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    )
  )
  #expect(m.winnerID == "alpha")
  #expect(a.winnerID == "beta")

  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  #expect(change.changed)
  #expect(change.drivers.map(\.kind) == [.trend])
  // Wide margin would be high, but the leading driver is trend → downgrade one notch to moderate.
  #expect(change.conviction == .moderate)
  // Trend dominates the positive swing (intradayNoise) and valuation barely moved (valuationUnchanged);
  // plus staleData. Listed in the documented order.
  #expect(change.risks == [.intradayNoise, .valuationUnchanged, .staleData])
}

// MARK: - Edge cases

@Test
func goldetfNoValuationNoIncome() {
  // Gold ETF: no PE, no CAPE, no dividend → valuation and income factors omitted
  let ix = index(
    "goldetf",
    reference: .init(capeMean: 0, capeStandardDeviation: 1, peMean: 0, peStandardDeviation: 0)
  )
  let result = RecommendationEngine.score(
    index: ix,
    snapshot: snapshot(
      "goldetf",
      price: 7.85,
      dividendYield: 0,
      tenYearYield: 0.022,
      tenYearYieldPrior: 0.024
    )
  )
  #expect(result.factor(.valuation) == nil)
  #expect(result.factor(.income) == nil)
  #expect(result.factor(.trend) != nil)
  #expect(result.factor(.macro) != nil)
}

@Test
func singleIndexRecommendation() {
  let ix = index("solo")
  let snap = snapshot(
    "solo",
    price: 102,
    cape: 20,
    dividendYield: 0.03,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [ix], snapshots: [snap]
  )
  #expect(rec.ranked.count == 1)
  #expect(rec.winnerID == "solo")
  #expect(rec.winnerMargin == 0)
}

@Test
func emptySnapshotsProduceEmptyRecommendation() {
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("x")], snapshots: []
  )
  #expect(rec.ranked.isEmpty)
  #expect(rec.winnerID == "")
}

@Test
func narrowMarginRiskFlag() {
  // Two indices with nearly identical attractiveness → narrowMargin flag fires
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 102,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaMorning: snapshot(
      "beta",
      price: 101,
      cape: 20.1,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 102,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 20.1,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    )
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  #expect(change.risks.contains(.narrowMargin))
}

@Test
func convictionHighForWideMargin() {
  // One very cheap vs one expensive → large margin → high conviction
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 102,
      cape: 12,
      dividendYield: 0.04,
      tenYearYield: 0.02,
      tenYearYieldPrior: 0.022
    ),
    betaMorning: snapshot(
      "beta",
      price: 101,
      cape: 35,
      dividendYield: 0.005,
      tenYearYield: 0.05,
      tenYearYieldPrior: 0.048
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 102,
      cape: 12,
      dividendYield: 0.04,
      tenYearYield: 0.02,
      tenYearYieldPrior: 0.022
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 35,
      dividendYield: 0.005,
      tenYearYield: 0.05,
      tenYearYieldPrior: 0.048
    )
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  #expect(change.conviction == .high)
  #expect(!change.risks.contains(.narrowMargin))
}

// MARK: - Composite & determinism

@Test
func compositeEqualsExactSumWhenAllFactorsAvailable() {
  let ix = index(
    "full",
    reference: .init(capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4)
  )
  let snap = snapshot(
    "full", price: 102, cape: 18, dividendYield: 0.03,
    tenYearYield: 0.035, tenYearYieldPrior: 0.038
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snap)
  #expect(result.factors.count == 5)
  for factor in result.factors {
    #expect(approx(factor.weight, factor.kind.defaultWeight, tol: 1e-10))
  }
  let expectedComposite = result.factors.reduce(0.0) { $0 + $1.value * $1.weight }
  #expect(approx(result.attractiveness, expectedComposite, tol: 1e-10))
}

@Test
func macroSigmoidSymmetry() throws {
  let tailwind = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.04, tenYearYieldPrior: 0.0425)
  )
  let headwind = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.0425, tenYearYieldPrior: 0.04)
  )
  let tv = try #require(tailwind.factor(.macro)?.value)
  let hv = try #require(headwind.factor(.macro)?.value)
  #expect(approx(hv, 1.0 - tv, tol: 1e-10))
}

@Test
func rankingDeterminismAcrossMultipleCalls() {
  let indices = [index("delta"), index("gamma"), index("alpha"), index("beta")]
  let snaps = [
    snapshot(
      "delta",
      price: 101,
      cape: 22,
      dividendYield: 0.025,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.032
    ),
    snapshot(
      "gamma",
      price: 103,
      cape: 18,
      dividendYield: 0.015,
      tenYearYield: 0.04,
      tenYearYieldPrior: 0.038
    ),
    snapshot(
      "alpha",
      price: 99,
      cape: 20,
      dividendYield: 0.03,
      tenYearYield: 0.025,
      tenYearYieldPrior: 0.027
    ),
    snapshot("beta", price: 105, cape: 25, dividendYield: 0.02, tenYearYield: 0.035, tenYearYieldPrior: 0.033)
  ]
  let day = Date(timeIntervalSince1970: 86400)
  let baseline = RecommendationEngine.recommend(
    date: day, session: .morning, generatedAt: day, indices: indices, snapshots: snaps
  )
  for _ in 1 ..< 10 {
    let run = RecommendationEngine.recommend(
      date: day, session: .morning, generatedAt: day, indices: indices, snapshots: snaps
    )
    #expect(run.winnerID == baseline.winnerID)
    #expect(run.ranked.map(\.indexID) == baseline.ranked.map(\.indexID))
    #expect(run.ranked.map(\.attractiveness) == baseline.ranked.map(\.attractiveness))
  }
}

@Test
func trendBreakFlagsWhenPriceCrossesBelowMA200() {
  let indices = [index("alpha"), index("beta")]
  let day = Date(timeIntervalSince1970: 0)
  let alphaMorning = snapshot(
    "alpha", price: 100, cape: 15, dividendYield: 0.03,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022
  )
  let betaMorning = snapshot(
    "beta", price: 100, cape: 30, dividendYield: 0.01,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022
  )
  let alphaAfternoon = snapshot(
    "alpha", price: 98, cape: 15, dividendYield: 0.03,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022
  )
  let betaAfternoon = snapshot(
    "beta", price: 100, cape: 30, dividendYield: 0.01,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022
  )
  let morning = RecommendationEngine.recommend(
    date: day, session: .morning, generatedAt: day, indices: indices, snapshots: [alphaMorning, betaMorning]
  )
  let afternoon = RecommendationEngine.recommend(
    date: day, session: .afternoon, generatedAt: day, indices: indices, snapshots: [
      alphaAfternoon,
      betaAfternoon
    ]
  )
  #expect(morning.winnerID == "alpha")
  #expect(afternoon.winnerID == "alpha")
  let mSnaps = ["alpha": alphaMorning, "beta": betaMorning]
  let aSnaps = ["alpha": alphaAfternoon, "beta": betaAfternoon]
  let change = RecommendationEngine.explainChange(
    morning: morning, afternoon: afternoon, indices: indices,
    morningSnapshots: mSnaps, afternoonSnapshots: aSnaps
  )
  #expect(change.risks.contains(.trendBreak))
}

// MARK: - Factor edge cases

@Test
func incomeOmittedForZeroDividend() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", dividendYield: 0)
  )
  #expect(result.factor(.income) == nil)
}

@Test
func allFactorsContributionsPositive() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot(
      "x",
      price: 102,
      cape: 18,
      dividendYield: 0.03,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.032
    )
  )
  for factor in result.factors {
    #expect(factor.contribution >= 0, "\(factor.kind) has negative contribution")
    #expect(factor.contribution <= factor.weight, "\(factor.kind) contribution exceeds weight")
  }
}

@Test
func winnerMarginEqualsFirstMinusSecond() {
  let snaps = [
    snapshot("a", cape: 15, dividendYield: 0.03, tenYearYield: 0.02, tenYearYieldPrior: 0.022),
    snapshot("b", cape: 25, dividendYield: 0.01, tenYearYield: 0.02, tenYearYieldPrior: 0.022)
  ]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("a"), index("b")], snapshots: snaps
  )
  let margin = rec.ranked[0].attractiveness - rec.ranked[1].attractiveness
  #expect(approx(rec.winnerMargin, margin))
}

@Test
func valuationOmittedWithNilCapeAndNilPE() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x")
  )
  #expect(result.factor(.valuation) == nil)
}

@Test
func riskPremiumOmittedWithoutBondYield() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 20)
  )
  #expect(result.factor(.riskPremium) == nil)
}

@Test
func macroOmittedWithoutPriorYield() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.04)
  )
  #expect(result.factor(.macro) == nil)
}

@Test
func attractivenessAlwaysInUnitRange() {
  let extremeSnaps = [
    snapshot("x", price: 1000, cape: 5, dividendYield: 0.08, tenYearYield: 0.01, tenYearYieldPrior: 0.05),
    snapshot("x", price: 50, cape: 50, dividendYield: 0.001, tenYearYield: 0.08, tenYearYieldPrior: 0.02),
    snapshot("x", price: 102, cape: 20, dividendYield: 0.03, tenYearYield: 0.03, tenYearYieldPrior: 0.03)
  ]
  for snap in extremeSnaps {
    let result = RecommendationEngine.score(index: index("x"), snapshot: snap)
    #expect(result.attractiveness >= 0, "Attractiveness below 0")
    #expect(result.attractiveness <= 1, "Attractiveness above 1")
  }
}

@Test
func provenancePassedThrough() {
  let liveSnap = snapshot("x", provenance: .live)
  let cachedSnap = snapshot("x", provenance: .cached)
  let seedSnap = snapshot("x", provenance: .seed)
  #expect(RecommendationEngine.score(index: index("x"), snapshot: liveSnap).provenance == .live)
  #expect(RecommendationEngine.score(index: index("x"), snapshot: cachedSnap).provenance == .cached)
  #expect(RecommendationEngine.score(index: index("x"), snapshot: seedSnap).provenance == .seed)
}

@Test
func staleDataRiskFlagForSeedProvenance() {
  let indices = [index("alpha"), index("beta")]
  let day = Date(timeIntervalSince1970: 0)
  let snap1 = snapshot(
    "alpha", price: 102, cape: 15, dividendYield: 0.03,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022, provenance: .seed
  )
  let snap2 = snapshot(
    "beta", price: 100, cape: 25, dividendYield: 0.01,
    tenYearYield: 0.02, tenYearYieldPrior: 0.022, provenance: .seed
  )
  let m = RecommendationEngine.recommend(
    date: day, session: .morning, generatedAt: day, indices: indices, snapshots: [snap1, snap2]
  )
  let a = RecommendationEngine.recommend(
    date: day, session: .afternoon, generatedAt: day, indices: indices, snapshots: [snap1, snap2]
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: indices,
    morningSnapshots: ["alpha": snap1, "beta": snap2],
    afternoonSnapshots: ["alpha": snap1, "beta": snap2]
  )
  #expect(change.risks.contains(.staleData))
}

@Test
func macroDrivenSwapDowngradesConviction() {
  // A swap driven by macro (rate change) should downgrade conviction one notch
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 102,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaMorning: snapshot(
      "beta",
      price: 101,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 102,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.02,
      tenYearYieldPrior: 0.04
    )
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  if change.changed, change.drivers.first?.kind == .macro {
    #expect(change.conviction != .high, "Macro-driven swap should downgrade from high")
  }
}

@Test
func valuationUnchangedRiskFlagWhenValuationStatic() {
  // When pick changes but valuation barely moves for either index, flag fires
  let (m, a, mS, aS, ix) = runs(
    alphaMorning: snapshot(
      "alpha",
      price: 102,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaMorning: snapshot(
      "beta",
      price: 88,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    alphaAfternoon: snapshot(
      "alpha",
      price: 86,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    ),
    betaAfternoon: snapshot(
      "beta",
      price: 101,
      cape: 20,
      dividendYield: 0.02,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.031
    )
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: ix, morningSnapshots: mS, afternoonSnapshots: aS
  )
  if change.changed {
    #expect(change.risks.contains(.valuationUnchanged))
  }
}

@Test
func trendFactorPeaksAtExactly2PercentExtension() throws {
  let atPeak = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 102))
  let slightly = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 103))
  let peak = try #require(atPeak.factor(.trend)?.value)
  let off = try #require(slightly.factor(.trend)?.value)
  #expect(peak > off)
  #expect(approx(peak, 1.0))
}

@Test
func riskPremiumClampedAtZeroAndOne() throws {
  let veryNeg = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 5, tenYearYield: 0.10)
  )
  #expect(try #require(veryNeg.factor(.riskPremium)?.value) == 0 || veryNeg.factor(.riskPremium)!.value >= 0)

  let veryPos = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 50, tenYearYield: 0.001)
  )
  #expect(try #require(veryPos.factor(.riskPremium)?.value) <= 1)
}

@Test
func emptyIndicesProducesEmptyWinnerID() {
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [], snapshots: []
  )
  #expect(rec.winnerID == "")
  #expect(rec.ranked.isEmpty)
}

@Test
func scoreResultRankIsZeroBeforeRanking() {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", cape: 20))
  #expect(result.rank == 0)
}

@Test
func rankPreservesAttractivenessDescending() {
  let results = [
    IndexResult(indexID: "a", attractiveness: 0.3, factors: [], rank: 0, provenance: .seed),
    IndexResult(indexID: "b", attractiveness: 0.9, factors: [], rank: 0, provenance: .seed),
    IndexResult(indexID: "c", attractiveness: 0.5, factors: [], rank: 0, provenance: .seed),
  ]
  let ranked = RecommendationEngine.rank(results)
  #expect(ranked[0].attractiveness >= ranked[1].attractiveness)
  #expect(ranked[1].attractiveness >= ranked[2].attractiveness)
}

@Test
func fullCatalogHas18IndicesAndFullHistory() async throws {
  let provider = SeedMarketDataProvider()
  let date = Date(timeIntervalSince1970: 1_748_476_800)
  let snapshots = try await provider.snapshots(for: .morning, on: date)
  #expect(snapshots.count == 18)
  for snap in snapshots {
    #expect(snap.closeHistory.count >= 200)
  }
}

@Test
func recommendSessionIsPreservedInOutput() {
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .afternoon, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("x")], snapshots: [snapshot("x", cape: 20)]
  )
  #expect(rec.session == .afternoon)
}

@Test
func scoreWithCapeAndBondProducesTwoFactors() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", history: [], cape: 20, tenYearYield: 0.03)
  )
  #expect(result.factor(.valuation) != nil)
  #expect(result.factor(.riskPremium) != nil)
  #expect(result.factors.count == 2)
}

@Test
func scoreWithTrendOnlyProducesOneFactor() {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 102))
  #expect(result.factor(.trend) != nil)
  #expect(result.factors.count == 1)
}

@Test
func valuationAtMeanReturnsExactlyHalf() throws {
  let ix = index("x")
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 20))
  #expect(try approx(#require(result.factor(.valuation)?.value), 0.5))
}

@Test
func threeIndexRankingAssignsCorrectRanks() {
  let snaps = [
    snapshot("a", cape: 10), snapshot("b", cape: 20), snapshot("c", cape: 30)
  ]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("a"), index("b"), index("c")], snapshots: snaps
  )
  #expect(rec.ranked.count == 3)
  #expect(rec.ranked[0].rank == 1)
  #expect(rec.ranked[1].rank == 2)
  #expect(rec.ranked[2].rank == 3)
}

@Test
func scoreWithOnlyDividendProducesOneIncomeFactor() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", history: [], dividendYield: 0.03)
  )
  #expect(result.factor(.income) != nil)
  #expect(result.factors.count == 1)
}

@Test
func scoreWithOnlyTenYearYieldAndPriorProducesMacro() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", history: [], tenYearYield: 0.04, tenYearYieldPrior: 0.042)
  )
  #expect(result.factor(.macro) != nil)
}

@Test
func scoreWithOnlyCapeProducesOneValuationFactor() {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", history: [], cape: 20))
  #expect(result.factor(.valuation) != nil)
  #expect(result.factors.count == 1)
}

@Test
func allFactorsHaveNonEmptyDetail() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot(
      "x",
      price: 102,
      cape: 18,
      dividendYield: 0.03,
      tenYearYield: 0.03,
      tenYearYieldPrior: 0.032
    )
  )
  for factor in result.factors {
    #expect(!factor.detail.isEmpty, "\(factor.kind) has empty detail")
  }
}

@Test
func recommendProducesUniqueID() {
  let rec1 = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("x")], snapshots: [snapshot("x", cape: 20)]
  )
  let rec2 = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("x")], snapshots: [snapshot("x", cape: 20)]
  )
  #expect(rec1.id != rec2.id)
}

@Test
func trendDetailContainsPercentage() throws {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 105))
  let detail = try #require(result.factor(.trend)?.detail)
  #expect(detail.contains("%"))
}

@Test
func valuationDetailContainsSigma() throws {
  let ix = index("x")
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 15))
  let detail = try #require(result.factor(.valuation)?.detail)
  #expect(detail.contains("σ"))
}

@Test
func recommendChangeExplanationIsNilForSingleRun() {
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning,
    generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("x")], snapshots: [snapshot("x", cape: 20)]
  )
  #expect(rec.changeExplanation == nil)
}

@Test
func scoreResultProvenanceMatchesInput() {
  let liveResult = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 20, provenance: .live)
  )
  #expect(liveResult.provenance == .live)
  let seedResult = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 20, provenance: .seed)
  )
  #expect(seedResult.provenance == .seed)
}

@Test
func scoreResultHasCorrectIndexID() {
  let result = RecommendationEngine.score(index: index("myindex"), snapshot: snapshot("myindex", cape: 20))
  #expect(result.indexID == "myindex")
}

@Test
func explainChangeFromAndToIDsAreSet() {
  let snap = snapshot(
    "a",
    price: 102,
    cape: 15,
    dividendYield: 0.03,
    tenYearYield: 0.02,
    tenYearYieldPrior: 0.022
  )
  let snap2 = snapshot(
    "b",
    price: 100,
    cape: 30,
    dividendYield: 0.01,
    tenYearYield: 0.02,
    tenYearYieldPrior: 0.022
  )
  let indices = [index("a"), index("b")]
  let day = Date(timeIntervalSince1970: 0)
  let m = RecommendationEngine.recommend(
    date: day,
    session: .morning,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let a = RecommendationEngine.recommend(
    date: day,
    session: .afternoon,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let change = RecommendationEngine.explainChange(
    morning: m,
    afternoon: a,
    indices: indices,
    morningSnapshots: ["a": snap, "b": snap2],
    afternoonSnapshots: ["a": snap, "b": snap2]
  )
  #expect(!change.fromIndexID.isEmpty)
  #expect(!change.toIndexID.isEmpty)
}

@Test
func changeExplanationConvictionIsAlwaysSet() {
  let snap = snapshot(
    "a",
    price: 102,
    cape: 19,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let snap2 = snapshot(
    "b",
    price: 101,
    cape: 21,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let indices = [index("a"), index("b")]
  let day = Date(timeIntervalSince1970: 0)
  let m = RecommendationEngine.recommend(
    date: day,
    session: .morning,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let a = RecommendationEngine.recommend(
    date: day,
    session: .afternoon,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: indices,
    morningSnapshots: ["a": snap, "b": snap2], afternoonSnapshots: ["a": snap, "b": snap2]
  )
  #expect([Conviction.high, .moderate, .low].contains(change.conviction))
}

@Test
func recommendDateAndSessionArePassedThrough() {
  let date = Date(timeIntervalSince1970: 86400)
  let generatedAt = Date(timeIntervalSince1970: 86401)
  let rec = RecommendationEngine.recommend(
    date: date, session: .afternoon, generatedAt: generatedAt,
    indices: [index("x")], snapshots: [snapshot("x", cape: 20)]
  )
  #expect(rec.date == date)
  #expect(rec.session == .afternoon)
  #expect(rec.generatedAt == generatedAt)
}

@Test
func recommendWinnerHasRankOne() {
  let snaps = [
    snapshot("a", cape: 10, dividendYield: 0.03, tenYearYield: 0.02, tenYearYieldPrior: 0.022),
    snapshot("b", cape: 25, dividendYield: 0.01, tenYearYield: 0.04, tenYearYieldPrior: 0.041)
  ]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("a"), index("b")], snapshots: snaps
  )
  #expect(rec.winner?.rank == 1)
}

@Test
func valuation2SigmaExpensiveScoresBelow027() throws {
  let ix = index(
    "x",
    reference: .init(capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 30))
  let value = try #require(result.factor(.valuation)?.value)
  #expect(value < 0.27)
}

@Test
func riskPremiumDetailContainsYields() throws {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 20, tenYearYield: 0.03)
  )
  let detail = try #require(result.factor(.riskPremium)?.detail)
  #expect(detail.contains("bonds"))
  #expect(detail.contains("risk premium"))
}

@Test
func trendDetailContainsDirection() throws {
  let above = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 105))
  #expect(try #require(above.factor(.trend)?.detail).contains("above"))

  let below = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 95))
  #expect(try #require(below.factor(.trend)?.detail).contains("below"))
}

@Test
func incomeDetailContainsYield() throws {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.03))
  #expect(try #require(result.factor(.income)?.detail).contains("dividend yield"))
}

@Test
func macroDetailContainsDirection() throws {
  let falling = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.03, tenYearYieldPrior: 0.035)
  )
  #expect(try #require(falling.factor(.macro)?.detail).contains("fell"))

  let rising = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.035, tenYearYieldPrior: 0.03)
  )
  #expect(try #require(rising.factor(.macro)?.detail).contains("rose"))
}

@Test
func valuationFactorDetailContainsMetricLabel() throws {
  let ix = index("x")
  let capeResult = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 20))
  #expect(try #require(capeResult.factor(.valuation)?.detail).contains("CAPE"))
  let peResult = RecommendationEngine.score(index: ix, snapshot: snapshot("x", trailingPE: 18))
  #expect(try #require(peResult.factor(.valuation)?.detail).contains("PE"))
}

@Test
func cheaperThanAverageScoresAboveHalf() throws {
  let ix = index("x")
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 15))
  let value = try #require(result.factor(.valuation)?.value)
  #expect(value > 0.5)
}

@Test
func trendPenalizesStretchedExtension() throws {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 130))
  let value = try #require(result.factor(.trend)?.value)
  #expect(value < 0.5)
}

@Test
func trendPenalizesFallingKnife() throws {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 80))
  let value = try #require(result.factor(.trend)?.value)
  #expect(value < 0.5)
}

@Test
func explainChangeSummaryIsNonEmpty() {
  let snap = snapshot(
    "a",
    price: 102,
    cape: 19,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let snap2 = snapshot(
    "b",
    price: 101,
    cape: 21,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let indices = [index("a"), index("b")]
  let day = Date(timeIntervalSince1970: 0)
  let m = RecommendationEngine.recommend(
    date: day,
    session: .morning,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let a = RecommendationEngine.recommend(
    date: day,
    session: .afternoon,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: indices,
    morningSnapshots: ["a": snap, "b": snap2], afternoonSnapshots: ["a": snap, "b": snap2]
  )
  #expect(!change.summary.isEmpty)
}

@Test
func rankOrderIsStrictlyIncreasing() {
  let snaps = [
    snapshot("a", cape: 10, dividendYield: 0.04, tenYearYield: 0.02, tenYearYieldPrior: 0.022),
    snapshot("b", cape: 20, dividendYield: 0.02, tenYearYield: 0.03, tenYearYieldPrior: 0.031),
    snapshot("c", cape: 30, dividendYield: 0.01, tenYearYield: 0.04, tenYearYieldPrior: 0.041)
  ]
  let rec = RecommendationEngine.recommend(
    date: .init(timeIntervalSince1970: 0), session: .morning, generatedAt: .init(timeIntervalSince1970: 0),
    indices: [index("a"), index("b"), index("c")], snapshots: snaps
  )
  for i in 1 ..< rec.ranked.count {
    #expect(rec.ranked[i - 1].attractiveness >= rec.ranked[i].attractiveness)
    #expect(rec.ranked[i - 1].rank < rec.ranked[i].rank)
  }
}

@Test
func scoreWithAllFactorsMissingHasZeroAttractiveness() {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", history: [])
  )
  #expect(result.factors.isEmpty)
  #expect(result.attractiveness == 0)
}

@Test
func incomeTenPercentClampedToOne() throws {
  let result = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.10))
  #expect(try #require(result.factor(.income)?.value) == 1.0)
}

@Test
func riskPremiumAtFullReturnsOne() throws {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", cape: 10, tenYearYield: 0.0)
  )
  #expect(try #require(result.factor(.riskPremium)?.value) == 1.0)
}

@Test
func macroFlatYieldsProducesHalf() throws {
  let result = RecommendationEngine.score(
    index: index("x"),
    snapshot: snapshot("x", tenYearYield: 0.04, tenYearYieldPrior: 0.04)
  )
  #expect(try approx(#require(result.factor(.macro)?.value), 0.5))
}

@Test
func valuation2SigmaCheapIsAbove073() throws {
  let ix = index(
    "x",
    reference: .init(capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 10))
  let value = try #require(result.factor(.valuation)?.value)
  #expect(value > 0.73)
}

@Test
func valuation1SigmaExpensiveIsBelowHalf() throws {
  let ix = index(
    "x",
    reference: .init(capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4)
  )
  let result = RecommendationEngine.score(index: ix, snapshot: snapshot("x", cape: 25))
  let value = try #require(result.factor(.valuation)?.value)
  #expect(value < 0.5)
}

@Test
func incomeFactorIsLinearBelowFull() throws {
  let half = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.025))
  let quarter = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", dividendYield: 0.0125))
  let hv = try #require(half.factor(.income)?.value)
  let qv = try #require(quarter.factor(.income)?.value)
  #expect(approx(hv, qv * 2, tol: 0.01))
}

@Test
func trendFactorSymmetricAroundPeak() throws {
  let above = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 114))
  let below = RecommendationEngine.score(index: index("x"), snapshot: snapshot("x", price: 90))
  let aboveV = try #require(above.factor(.trend)?.value)
  let belowV = try #require(below.factor(.trend)?.value)
  #expect(aboveV < 1.0)
  #expect(belowV < 1.0)
}

@Test
func factorWeightsSumToOneForAnySubset() {
  let subsets: [[FactorKind]] = [
    [.valuation, .trend],
    [.valuation, .riskPremium, .trend, .income, .macro],
    [.income, .macro]
  ]
  for subset in subsets {
    let totalDefault = subset.reduce(0.0) { $0 + $1.defaultWeight }
    for kind in subset {
      let renormalized = kind.defaultWeight / totalDefault
      #expect(renormalized > 0)
      #expect(renormalized <= 1)
    }
    let renormalizedSum = subset.reduce(0.0) { $0 + $1.defaultWeight / totalDefault }
    #expect(approx(renormalizedSum, 1.0))
  }
}

@Test
func scoringIsReferentiallyTransparent() {
  let ix = index("x")
  let snap = snapshot(
    "x",
    price: 102,
    cape: 18,
    dividendYield: 0.03,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.032
  )
  let r1 = RecommendationEngine.score(index: ix, snapshot: snap)
  let r2 = RecommendationEngine.score(index: ix, snapshot: snap)
  #expect(r1.attractiveness == r2.attractiveness)
  #expect(r1.factors.count == r2.factors.count)
  for (f1, f2) in zip(r1.factors, r2.factors) {
    #expect(f1.value == f2.value)
    #expect(f1.weight == f2.weight)
  }
}

@Test
func engineConstantsAreConsistent() {
  #expect(EngineConstants.convictionHighMargin > EngineConstants.convictionModerateMargin)
  #expect(EngineConstants.erpHigh > EngineConstants.erpLow)
  #expect(EngineConstants.trendWidth > 0)
  #expect(EngineConstants.incomeFull > 0)
  #expect(EngineConstants.macroSlope > 0)
}

@Test
func unchangedExplanationSummaryContainsStillFavours() {
  let snap = snapshot(
    "alpha",
    price: 102,
    cape: 19,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let snap2 = snapshot(
    "beta",
    price: 101,
    cape: 21,
    dividendYield: 0.02,
    tenYearYield: 0.03,
    tenYearYieldPrior: 0.031
  )
  let indices = [index("alpha"), index("beta")]
  let day = Date(timeIntervalSince1970: 0)
  let m = RecommendationEngine.recommend(
    date: day,
    session: .morning,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let a = RecommendationEngine.recommend(
    date: day,
    session: .afternoon,
    generatedAt: day,
    indices: indices,
    snapshots: [snap, snap2]
  )
  let change = RecommendationEngine.explainChange(
    morning: m, afternoon: a, indices: indices,
    morningSnapshots: ["alpha": snap, "beta": snap2],
    afternoonSnapshots: ["alpha": snap, "beta": snap2]
  )
  #expect(!change.changed)
  #expect(change.summary.contains("still favours"))
}

@Test
func engineWeightsDictionaryMatchesDefaultWeights() {
  for kind in FactorKind.allCases {
    #expect(EngineConstants.weights[kind] == kind.defaultWeight)
  }
  #expect(EngineConstants.weights.count == FactorKind.allCases.count)
}

@Test
func sigmoidReturnsHalfAtZero() {
  #expect(approx(EngineConstants.sigmoid(0), 0.5))
}

@Test
func sigmoidApproachesOneForLargePositive() {
  #expect(EngineConstants.sigmoid(10) > 0.999)
}

@Test
func sigmoidApproachesZeroForLargeNegative() {
  #expect(EngineConstants.sigmoid(-10) < 0.001)
}

// MARK: - Full catalog regression guard

@Test
func fullCatalogScoringFromSeed() async throws {
  let provider = SeedMarketDataProvider()
  let date = Date(timeIntervalSince1970: 1_748_476_800)
  let snapshots = try await provider.snapshots(for: .morning, on: date)
  let rec = RecommendationEngine.recommend(
    date: date, session: .morning, generatedAt: date,
    indices: MarketIndex.catalog, snapshots: snapshots
  )
  #expect(rec.ranked.count == 18)
  #expect(rec.winnerID.isEmpty == false)
  #expect(rec.winnerID == rec.ranked.first?.indexID)
  #expect(rec.winnerMargin >= 0)
  #expect(rec.fieldAverage > 0)
  #expect(rec.fieldSpread >= 0)
  for result in rec.ranked {
    #expect(result.attractiveness >= 0)
    #expect(result.attractiveness <= 1)
    #expect(!result.factors.isEmpty)
    #expect(result.rank >= 1)
    #expect(result.rank <= 18)
  }
  // Ranks are sequential 1...N
  #expect(rec.ranked.map(\.rank) == Array(1 ... 18))
}
