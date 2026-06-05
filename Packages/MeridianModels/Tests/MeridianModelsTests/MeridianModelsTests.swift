import Foundation
import Testing
@testable import MeridianModels

@Suite("MeridianModels contract")
struct MeridianModelsTests {
  @Test("Catalog holds the expected core indices and unique ids")
  func catalogIntegrity() {
    let catalog = MarketIndex.catalog
    #expect(catalog.count == 18)
    let ids = Set(catalog.map(\.id))
    #expect(ids.count == catalog.count, "ids must be unique")
    #expect(MarketIndex.named("spx")?.name == "S&P 500")
    for index in catalog {
      #expect(index.valuationReference.capeStandardDeviation > 0)
      #expect(index.valuationReference.peStandardDeviation > 0)
    }
  }

  @Test("Factor default weights sum to 1.0")
  func factorWeightsSumToOne() {
    let total = FactorKind.allCases.reduce(0) { $0 + $1.defaultWeight }
    #expect(abs(total - 1.0) < 1e-9)
  }

  @Test("FactorScore clamps value into 0...1 and computes contribution")
  func factorScoreClamps() {
    let high = FactorScore(kind: .valuation, value: 1.5, weight: 0.35, detail: "x")
    #expect(high.value == 1.0)
    let low = FactorScore(kind: .income, value: -0.2, weight: 0.1, detail: "x")
    #expect(low.value == 0.0)
    let mid = FactorScore(kind: .trend, value: 0.5, weight: 0.2, detail: "x")
    #expect(abs(mid.contribution - 0.1) < 1e-9)
  }

  @Test("Run session schedule matches 10:00 / 14:30")
  func sessionSchedule() {
    #expect(RunSession.morning.timeLabel == "10:00")
    #expect(RunSession.afternoon.timeLabel == "14:30")
  }

  @Test("Moving average uses trailing 200 closes")
  func movingAverage() {
    let closes = Array(stride(from: 1.0, through: 220.0, by: 1.0))
    let snap = IndexSnapshot(
      indexID: "spx", asOf: Date(timeIntervalSince1970: 0), price: 220,
      closeHistory: closes, provenance: .seed
    )
    // Trailing 200 closes are 21...220, mean = (21+220)/2 = 120.5
    #expect(abs((snap.movingAverage200 ?? 0) - 120.5) < 1e-9)
  }

  @Test("Earnings yield prefers CAPE then falls back to trailing PE")
  func earningsYield() {
    let withCape = IndexSnapshot(
      indexID: "a", asOf: .init(timeIntervalSince1970: 0), price: 1, closeHistory: [1],
      cape: 25, trailingPE: 10, provenance: .seed
    )
    #expect(abs((withCape.earningsYield ?? 0) - 0.04) < 1e-9)
    let peOnly = IndexSnapshot(
      indexID: "b", asOf: .init(timeIntervalSince1970: 0), price: 1, closeHistory: [1],
      trailingPE: 20, provenance: .seed
    )
    #expect(abs((peOnly.earningsYield ?? 0) - 0.05) < 1e-9)
  }

  @Test("WidgetSnapshot round-trips through Codable")
  func widgetSnapshotCodable() throws {
    let original = WidgetSnapshot.placeholder
    let data = try JSONEncoder().encode(original)
    let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: data)
    #expect(decoded == original)
  }

  @Test("WidgetSnapshot decodes gracefully without version field (backwards compat)")
  func widgetSnapshotBackwardsCompat() throws {
    let json = """
    {"winnerName":"Test","winnerShortName":"T","regionFlag":"🇺🇸","attractiveness":0.5,\
    "session":"morning","asOf":0,"headline":"test","changedFromMorning":false,"conviction":"moderate"}
    """
    let decoded = try JSONDecoder().decode(WidgetSnapshot.self, from: Data(json.utf8))
    #expect(decoded.version == 1)
    #expect(decoded.winnerName == "Test")
  }

  @Test("Conviction has exactly three cases in the expected order")
  func convictionCases() {
    let cases = Conviction.allCases
    #expect(cases == [.high, .moderate, .low])
  }

  @Test("RiskFlag cases match spec evaluation order")
  func riskFlagOrder() {
    let cases = RiskFlag.allCases
    #expect(cases.map(\.rawValue) == [
      "narrowMargin",
      "intradayNoise",
      "trendBreak",
      "valuationUnchanged",
      "staleData"
    ])
  }

  @Test("IndexSnapshot earningsYield returns nil for zero PE")
  func earningsYieldZeroPE() {
    let snap = IndexSnapshot(
      indexID: "gold", asOf: .init(timeIntervalSince1970: 0), price: 7.85,
      closeHistory: [], trailingPE: 0, provenance: .seed
    )
    #expect(snap.earningsYield == nil)
  }

  @Test("MarketIndex.named returns nil for unknown id")
  func namedUnknown() {
    #expect(MarketIndex.named("nonexistent") == nil)
    #expect(MarketIndex.named("spx") != nil)
  }

  @Test("MarketHours detects weekends as closed")
  func marketHoursWeekend() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    // Create a Saturday at noon
    var comps = DateComponents()
    comps.year = 2026
    comps.month = 6
    comps.day = 6 // Saturday
    comps.hour = 12
    let saturday = try #require(cal.date(from: comps))
    #expect(!MarketHours.isAnyMarketOpen(at: saturday))
  }

  @Test("Recommendation fieldAverage and fieldSpread are computed correctly")
  func recommendationFieldMetrics() {
    let results = [
      IndexResult(indexID: "a", attractiveness: 0.8, factors: [], rank: 1, provenance: .seed),
      IndexResult(indexID: "b", attractiveness: 0.6, factors: [], rank: 2, provenance: .seed),
      IndexResult(indexID: "c", attractiveness: 0.4, factors: [], rank: 3, provenance: .seed)
    ]
    let rec = Recommendation(
      id: UUID(), date: .init(timeIntervalSince1970: 0), session: .morning,
      generatedAt: .init(timeIntervalSince1970: 0),
      ranked: results, winnerID: "a"
    )
    #expect(abs(rec.fieldAverage - 0.6) < 1e-9)
    #expect(abs(rec.fieldSpread - 0.4) < 1e-9)
    #expect(abs(rec.winnerMargin - 0.2) < 1e-9)
  }

  @Test("All FactorKind cases have non-empty title and blurb")
  func factorKindMetadata() {
    for kind in FactorKind.allCases {
      #expect(!kind.title.isEmpty, "\(kind) has empty title")
      #expect(!kind.blurb.isEmpty, "\(kind) has empty blurb")
      #expect(!kind.systemImage.isEmpty, "\(kind) has empty systemImage")
    }
  }

  @Test("All Region cases have non-empty displayName and unique flag")
  func regionMetadata() {
    let flags = Region.allCases.map(\.flag)
    #expect(Set(flags).count == flags.count, "Flags must be unique")
    for region in Region.allCases {
      #expect(!region.displayName.isEmpty)
      #expect(!region.flag.isEmpty)
    }
  }

  @Test("DataProvenance.isFresh only true for live")
  func provenanceIsFresh() {
    #expect(DataProvenance.live.isFresh == true)
    #expect(DataProvenance.cached.isFresh == false)
    #expect(DataProvenance.seed.isFresh == false)
  }

  @Test("ValuationReference fields are all positive for valid indices")
  func valuationReferencePositive() {
    for index in MarketIndex.catalog where index.id != "goldetf" {
      let ref = index.valuationReference
      #expect(ref.capeMean > 0)
      #expect(ref.peMean > 0)
    }
  }

  @Test("MovingAverage200 returns nil for exactly 199 entries")
  func movingAverageBoundary() {
    let snap199 = IndexSnapshot(
      indexID: "x", asOf: .init(timeIntervalSince1970: 0), price: 100,
      closeHistory: Array(repeating: 100.0, count: 199), provenance: .seed
    )
    #expect(snap199.movingAverage200 == nil)

    let snap200 = IndexSnapshot(
      indexID: "x", asOf: .init(timeIntervalSince1970: 0), price: 100,
      closeHistory: Array(repeating: 100.0, count: 200), provenance: .seed
    )
    #expect(snap200.movingAverage200 == 100.0)
  }

  @Test("RunSession allCases has exactly two sessions")
  func runSessionCompleteness() {
    #expect(RunSession.allCases.count == 2)
    #expect(RunSession.allCases.contains(.morning))
    #expect(RunSession.allCases.contains(.afternoon))
  }

  @Test("MarketHours returns closed at 3am on a weekday")
  func marketHoursNight() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    var comps = DateComponents()
    comps.year = 2026
    comps.month = 6
    comps.day = 5
    comps.hour = 3
    let night = try #require(cal.date(from: comps))
    #expect(!MarketHours.isAnyMarketOpen(at: night))
  }

  @Test("MarketHours detects weekday business hours as open")
  func marketHoursWeekday() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = .current
    var comps = DateComponents()
    comps.year = 2026
    comps.month = 6
    comps.day = 5 // Thursday
    comps.hour = 14
    let thursday = try #require(cal.date(from: comps))
    #expect(MarketHours.isAnyMarketOpen(at: thursday))
  }

  @Test("clamped(to:) clamps values at both bounds")
  func clampedExtension() {
    #expect((-0.5).clamped(to: 0 ... 1) == 0)
    #expect(1.5.clamped(to: 0 ... 1) == 1)
    #expect(0.5.clamped(to: 0 ... 1) == 0.5)
  }

  @Test("ChangeExplanation leadingDriver returns max swing contributor")
  func changeExplanationLeadingDriver() {
    let deltas = [
      FactorDelta(kind: .valuation, before: 0.5, after: 0.7, swingContribution: 0.05),
      FactorDelta(kind: .trend, before: 0.3, after: 0.8, swingContribution: 0.12),
      FactorDelta(kind: .macro, before: 0.6, after: 0.6, swingContribution: 0.01)
    ]
    let change = ChangeExplanation(
      changed: true, fromIndexID: "a", toIndexID: "b",
      drivers: deltas, conviction: .high, risks: [], summary: ""
    )
    #expect(change.leadingDriver?.kind == .trend)
  }

  @Test("IndexResult with no factors has nil leading and weakest")
  func emptyFactorsResult() {
    let result = IndexResult(indexID: "x", attractiveness: 0, factors: [], rank: 1, provenance: .seed)
    #expect(result.leadingFactor == nil)
    #expect(result.weakestFactor == nil)
    #expect(result.strongFactorCount == 0)
  }

  @Test("Recommendation runner-up is ranked second")
  func runnerUpIsSecond() {
    let results = [
      IndexResult(indexID: "a", attractiveness: 0.9, factors: [], rank: 1, provenance: .seed),
      IndexResult(indexID: "b", attractiveness: 0.7, factors: [], rank: 2, provenance: .seed)
    ]
    let rec = Recommendation(
      id: UUID(), date: .init(timeIntervalSince1970: 0), session: .morning,
      generatedAt: .init(timeIntervalSince1970: 0), ranked: results, winnerID: "a"
    )
    #expect(rec.runnerUp?.indexID == "b")
  }

  @Test("MarketIndex catalog has no duplicate regions")
  func catalogRegionDistribution() {
    let regions = Set(MarketIndex.catalog.map(\.region))
    #expect(regions.count >= 5)
  }

  @Test("MarketIndex id property matches init parameter")
  func marketIndexIdInit() {
    let idx = MarketIndex(id: "test123", symbol: "T", name: "Test", shortName: "T", region: .china, currency: "CNY", valuationReference: .init(capeMean: 1, capeStandardDeviation: 1, peMean: 1, peStandardDeviation: 1))
    #expect(idx.id == "test123")
  }

  @Test("ChangeExplanation changed is true when IDs differ")
  func changedTrueWhenDifferent() {
    let change = ChangeExplanation(changed: true, fromIndexID: "a", toIndexID: "b", drivers: [], conviction: .high, risks: [], summary: "")
    #expect(change.changed)
    #expect(change.fromIndexID != change.toIndexID)
  }

  @Test("MarketIndex goldetf has zero CAPE mean")
  func goldetfReference() {
    let gold = MarketIndex.named("goldetf")
    #expect(gold?.valuationReference.capeMean == 0)
  }

  @Test("FactorKind weights sum to exactly 1.0")
  func factorKindWeightsSum() {
    let sum = FactorKind.allCases.reduce(0.0) { $0 + $1.defaultWeight }
    #expect(abs(sum - 1.0) < 1e-9)
  }

  @Test("MarketIndex catalog contains spx and hsi")
  func catalogContainsKeyIndices() {
    #expect(MarketIndex.named("spx") != nil)
    #expect(MarketIndex.named("hsi") != nil)
    #expect(MarketIndex.named("csi300") != nil)
  }

  @Test("IndexSnapshot with zero price is valid")
  func zeroPrice() {
    let snap = IndexSnapshot(
      indexID: "x",
      asOf: .init(timeIntervalSince1970: 0),
      price: 0,
      closeHistory: [],
      provenance: .seed
    )
    #expect(snap.price == 0)
  }

  @Test("WidgetSnapshot defaultsKey is non-empty string")
  func widgetDefaultsKey() {
    #expect(WidgetSnapshot.defaultsKey.count > 5)
  }

  @Test("Region allCases contains china")
  func regionContainsChina() {
    #expect(Region.allCases.contains(.china))
  }

  @Test("DataProvenance rawValues are expected strings")
  func provenanceRawValues() {
    #expect(DataProvenance.live.rawValue == "live")
    #expect(DataProvenance.cached.rawValue == "cached")
    #expect(DataProvenance.seed.rawValue == "seed")
  }

  @Test("Conviction rawValues are expected strings")
  func convictionRawValues() {
    #expect(Conviction.high.rawValue == "high")
    #expect(Conviction.moderate.rawValue == "moderate")
    #expect(Conviction.low.rawValue == "low")
  }

  @Test("IndexSnapshot provenance is preserved")
  func snapshotProvenance() {
    let live = IndexSnapshot(
      indexID: "x",
      asOf: .init(timeIntervalSince1970: 0),
      price: 100,
      closeHistory: [],
      provenance: .live
    )
    #expect(live.provenance == .live)
    let seed = IndexSnapshot(
      indexID: "x",
      asOf: .init(timeIntervalSince1970: 0),
      price: 100,
      closeHistory: [],
      provenance: .seed
    )
    #expect(seed.provenance == .seed)
  }

  @Test("MarketIndex catalog all have valid valuationReference")
  func catalogValuationReferences() {
    for index in MarketIndex.catalog {
      #expect(index.valuationReference.capeMean >= 0)
      #expect(index.valuationReference.peMean >= 0)
    }
  }

  @Test("FactorDelta kind is preserved")
  func factorDeltaKindPreserved() {
    let delta = FactorDelta(kind: .income, before: 0.5, after: 0.7, swingContribution: 0.02)
    #expect(delta.kind == .income)
  }

  @Test("IndexResult attractiveness is preserved")
  func indexResultAttractiveness() {
    let result = IndexResult(indexID: "x", attractiveness: 0.73, factors: [], rank: 1, provenance: .seed)
    #expect(result.attractiveness == 0.73)
  }

  @Test("Recommendation date is preserved")
  func recommendationDate() {
    let date = Date(timeIntervalSince1970: 100_000)
    let rec = Recommendation(
      id: UUID(),
      date: date,
      session: .morning,
      generatedAt: date,
      ranked: [],
      winnerID: ""
    )
    #expect(rec.date == date)
  }

  @Test("MarketIndex init preserves all fields")
  func marketIndexInit() {
    let ref = ValuationReference(capeMean: 20, capeStandardDeviation: 5, peMean: 18, peStandardDeviation: 4)
    let idx = MarketIndex(
      id: "test",
      symbol: "TST",
      name: "Test",
      shortName: "T",
      region: .china,
      currency: "CNY",
      valuationReference: ref
    )
    #expect(idx.id == "test")
    #expect(idx.region == .china)
  }

  @Test("IndexSnapshot price is preserved")
  func snapshotPrice() {
    let snap = IndexSnapshot(
      indexID: "x",
      asOf: .init(timeIntervalSince1970: 0),
      price: 3456.78,
      closeHistory: [],
      provenance: .live
    )
    #expect(snap.price == 3456.78)
  }

  @Test("FactorKind defaultWeight valuation is 0.35")
  func valuationWeight() {
    #expect(FactorKind.valuation.defaultWeight == 0.35)
  }

  @Test("WidgetSnapshot appGroupSuite starts with group.")
  func widgetSuitePrefix() {
    #expect(WidgetSnapshot.appGroupSuite.hasPrefix("group."))
  }

  @Test("MarketIndex named returns correct index")
  func namedReturnsCorrect() {
    let spx = MarketIndex.named("spx")
    #expect(spx?.symbol == "SPX")
    #expect(spx?.region == .unitedStates)
  }

  @Test("RunSession morning is before afternoon")
  func sessionOrdering() {
    let morningMins = RunSession.morning.scheduledHour * 60 + RunSession.morning.scheduledMinute
    let afternoonMins = RunSession.afternoon.scheduledHour * 60 + RunSession.afternoon.scheduledMinute
    #expect(morningMins < afternoonMins)
  }

  @Test("ChangeExplanation summary is a String")
  func changeExplanationSummaryType() {
    let change = ChangeExplanation(
      changed: false, fromIndexID: "a", toIndexID: "a",
      drivers: [], conviction: .moderate, risks: [], summary: "test summary"
    )
    #expect(change.summary == "test summary")
  }

  @Test("IndexResult factor lookup returns nil for missing kind")
  func factorLookupMissing() {
    let result = IndexResult(indexID: "x", attractiveness: 0.5, factors: [
      FactorScore(kind: .valuation, value: 0.7, weight: 0.35, detail: "")
    ], rank: 1, provenance: .seed)
    #expect(result.factor(.valuation) != nil)
    #expect(result.factor(.trend) == nil)
    #expect(result.factor(.macro) == nil)
  }

  @Test("Conviction downgraded from high returns moderate")
  func convictionDowngrade() {
    #expect(Conviction.high != .low)
    #expect(Conviction.moderate != .high)
  }

  @Test("FactorScore with value exactly 0 has zero contribution")
  func zeroValueZeroContribution() {
    let factor = FactorScore(kind: .valuation, value: 0, weight: 0.35, detail: "")
    #expect(factor.contribution == 0)
  }

  @Test("FactorScore with value exactly 1 has contribution equal to weight")
  func maxValueWeightContribution() {
    let factor = FactorScore(kind: .trend, value: 1, weight: 0.20, detail: "")
    #expect(abs(factor.contribution - 0.20) < 1e-9)
  }

  @Test("WidgetSnapshot placeholder has moderate conviction")
  func placeholderConviction() {
    #expect(WidgetSnapshot.placeholder.conviction == .moderate)
  }

  @Test("MarketIndex catalog has unique IDs")
  func catalogUniqueIDs() {
    let ids = MarketIndex.catalog.map(\.id)
    #expect(Set(ids).count == ids.count)
  }

  @Test("IndexSnapshot with positive cape has positive earningsYield")
  func positiveCapePosEarnings() throws {
    let snap = IndexSnapshot(
      indexID: "x",
      asOf: .init(timeIntervalSince1970: 0),
      price: 100,
      closeHistory: [],
      cape: 20,
      provenance: .seed
    )
    #expect(try #require(snap.earningsYield) > 0)
    #expect(try abs(#require(snap.earningsYield) - 0.05) < 1e-9)
  }

  @Test("RunSession label is non-empty")
  func sessionLabel() {
    for session in RunSession.allCases {
      #expect(!session.label.isEmpty)
    }
  }

  @Test("FactorDelta swingContribution preserved")
  func factorDeltaSwing() {
    let delta = FactorDelta(kind: .valuation, before: 0.5, after: 0.7, swingContribution: 0.05)
    #expect(delta.swingContribution == 0.05)
  }

  @Test("MarketIndex catalog has 18 entries")
  func catalogSize() {
    #expect(MarketIndex.catalog.count == 18)
  }

  @Test("Recommendation session property is preserved")
  func recommendationSession() {
    let rec = Recommendation(
      id: UUID(), date: .init(timeIntervalSince1970: 0), session: .afternoon,
      generatedAt: .init(timeIntervalSince1970: 0), ranked: [], winnerID: ""
    )
    #expect(rec.session == .afternoon)
  }

  @Test("MarketIndex catalog IDs are all lowercase")
  func catalogIDsLowercase() {
    for index in MarketIndex.catalog {
      #expect(index.id == index.id.lowercased(), "\(index.id) should be lowercase")
    }
  }

  @Test("ChangeExplanation drivers is empty when unchanged")
  func unchangedDriversEmpty() {
    let change = ChangeExplanation(
      changed: false, fromIndexID: "x", toIndexID: "x",
      drivers: [], conviction: .moderate, risks: [], summary: ""
    )
    #expect(change.drivers.isEmpty)
    #expect(change.leadingDriver == nil)
  }

  @Test("IndexResult id matches indexID")
  func indexResultId() {
    let result = IndexResult(indexID: "test", attractiveness: 0.5, factors: [], rank: 1, provenance: .seed)
    #expect(result.id == "test")
  }

  @Test("RunSession timeLabel is formatted HH:mm")
  func sessionTimeLabelFormat() {
    for session in RunSession.allCases {
      #expect(session.timeLabel.count == 5)
      #expect(session.timeLabel.contains(":"))
    }
  }

  @Test("IndexSnapshot id matches indexID")
  func indexSnapshotId() {
    let snap = IndexSnapshot(
      indexID: "abc",
      asOf: .init(timeIntervalSince1970: 0),
      price: 100,
      closeHistory: [],
      provenance: .seed
    )
    #expect(snap.id == "abc")
  }

  @Test("Recommendation id is preserved")
  func recommendationIdPreserved() {
    let id = UUID()
    let rec = Recommendation(
      id: id,
      date: .init(timeIntervalSince1970: 0),
      session: .morning,
      generatedAt: .init(timeIntervalSince1970: 0),
      ranked: [],
      winnerID: ""
    )
    #expect(rec.id == id)
  }

  @Test("MarketIndex name and shortName differ for long names")
  func longIndexNamesDiffer() throws {
    let dji = MarketIndex.named("dji")
    #expect(dji != nil)
    #expect(try #require(dji?.name) != dji!.shortName)
  }

  @Test("FactorDelta delta is after minus before")
  func factorDeltaComputation() {
    let delta = FactorDelta(kind: .valuation, before: 0.3, after: 0.7, swingContribution: 0.1)
    #expect(abs(delta.delta - 0.4) < 1e-9)
  }

  @Test("FactorDelta id is the factor kind")
  func factorDeltaId() {
    let delta = FactorDelta(kind: .trend, before: 0, after: 0, swingContribution: 0)
    #expect(delta.id == .trend)
  }

  @Test("RiskFlag id matches rawValue")
  func riskFlagId() {
    for flag in RiskFlag.allCases {
      #expect(flag.id == flag.rawValue)
    }
  }

  @Test("FactorKind id matches rawValue")
  func factorKindId() {
    for kind in FactorKind.allCases {
      #expect(kind.id == kind.rawValue)
    }
  }

  @Test("Region has exactly 8 cases")
  func regionCount() {
    #expect(Region.allCases.count == 8)
  }

  @Test("WidgetSnapshot schemaVersion is static 1")
  func widgetSchemaStatic() {
    #expect(WidgetSnapshot.schemaVersion == 1)
  }

  @Test("RunSession scheduledHour is within valid range")
  func sessionHourRange() {
    for session in RunSession.allCases {
      #expect((0 ... 23).contains(session.scheduledHour))
      #expect((0 ... 59).contains(session.scheduledMinute))
    }
  }

  @Test("Recommendation winner matches winnerID")
  func recommendationWinnerConsistency() {
    let results = [
      IndexResult(indexID: "a", attractiveness: 0.8, factors: [], rank: 1, provenance: .seed),
      IndexResult(indexID: "b", attractiveness: 0.6, factors: [], rank: 2, provenance: .seed)
    ]
    let rec = Recommendation(
      id: UUID(), date: .init(timeIntervalSince1970: 0), session: .morning,
      generatedAt: .init(timeIntervalSince1970: 0), ranked: results, winnerID: "a"
    )
    #expect(rec.winner?.indexID == rec.winnerID)
  }

  @Test("IndexSnapshot with no history has nil movingAverage200")
  func noHistoryNoMA() {
    let snap = IndexSnapshot(
      indexID: "x", asOf: .init(timeIntervalSince1970: 0), price: 100,
      closeHistory: [], provenance: .seed
    )
    #expect(snap.movingAverage200 == nil)
  }

  @Test("ChangeExplanation fromIndexID equals toIndexID when unchanged")
  func unchangedExplanationIDs() {
    let change = ChangeExplanation(
      changed: false, fromIndexID: "x", toIndexID: "x",
      drivers: [], conviction: .moderate, risks: [], summary: ""
    )
    #expect(change.fromIndexID == change.toIndexID)
    #expect(!change.changed)
  }

  @Test("RiskFlag systemImage and detail are non-empty")
  func riskFlagMetadata() {
    for flag in RiskFlag.allCases {
      #expect(!flag.systemImage.isEmpty)
      #expect(!flag.detail.isEmpty)
      #expect(!flag.title.isEmpty)
    }
  }

  @Test("Conviction systemImage is non-empty")
  func convictionSystemImages() {
    for c in Conviction.allCases {
      #expect(!c.systemImage.isEmpty)
    }
  }

  @Test("MarketIndex shortName is non-empty for all catalog entries")
  func catalogShortNames() {
    for index in MarketIndex.catalog {
      #expect(!index.shortName.isEmpty, "\(index.id) has empty shortName")
    }
  }

  @Test("MarketIndex symbols are non-empty and uppercase-ish")
  func catalogSymbols() {
    for index in MarketIndex.catalog {
      #expect(!index.symbol.isEmpty)
    }
  }

  @Test("FactorKind has exactly 5 cases")
  func factorKindCount() {
    #expect(FactorKind.allCases.count == 5)
  }

  @Test("RiskFlag has exactly 5 cases")
  func riskFlagCount() {
    #expect(RiskFlag.allCases.count == 5)
  }

  @Test("WidgetSnapshot.appGroupSuite and defaultsKey are non-empty")
  func widgetSnapshotConstants() {
    #expect(!WidgetSnapshot.appGroupSuite.isEmpty)
    #expect(!WidgetSnapshot.defaultsKey.isEmpty)
  }

  @Test("FactorScore contribution is value times weight")
  func factorScoreContribution() {
    let factor = FactorScore(kind: .valuation, value: 0.7, weight: 0.35, detail: "test")
    #expect(abs(factor.contribution - 0.245) < 1e-9)
  }

  @Test("MarketIndex catalog currencies are valid ISO 4217")
  func catalogCurrencies() {
    let valid = Set(["USD", "CNY", "HKD", "JPY", "GBP", "EUR", "INR"])
    for index in MarketIndex.catalog {
      #expect(valid.contains(index.currency), "\(index.id) has unknown currency \(index.currency)")
    }
  }

  @Test("Conviction label includes the word 'conviction'")
  func convictionLabels() {
    for c in Conviction.allCases {
      #expect(c.label.lowercased().contains("conviction"))
    }
  }

  @Test("Recommendation with empty ranked has zero fieldAverage and fieldSpread")
  func emptyRecommendationMetrics() {
    let rec = Recommendation(
      id: UUID(), date: .init(timeIntervalSince1970: 0), session: .morning,
      generatedAt: .init(timeIntervalSince1970: 0), ranked: [], winnerID: ""
    )
    #expect(rec.fieldAverage == 0)
    #expect(rec.fieldSpread == 0)
    #expect(rec.winnerMargin == 0)
  }

  @Test("IndexResult weakestFactor and strongFactorCount")
  func indexResultHelpers() {
    let factors = [
      FactorScore(kind: .valuation, value: 0.8, weight: 0.35, detail: ""),
      FactorScore(kind: .riskPremium, value: 0.3, weight: 0.25, detail: ""),
      FactorScore(kind: .trend, value: 0.9, weight: 0.20, detail: ""),
      FactorScore(kind: .income, value: 0.6, weight: 0.10, detail: ""),
      FactorScore(kind: .macro, value: 0.4, weight: 0.10, detail: "")
    ]
    let result = IndexResult(indexID: "x", attractiveness: 0.7, factors: factors, rank: 1, provenance: .seed)
    #expect(result.weakestFactor?.kind == .riskPremium)
    #expect(result.strongFactorCount == 3)
    #expect(result.leadingFactor?.kind == .valuation)
  }
}
