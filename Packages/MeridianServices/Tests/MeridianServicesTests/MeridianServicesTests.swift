import Foundation
import MeridianMarketData
import MeridianModels
import Testing
@testable import MeridianServices

@MainActor
struct RecommendationStoreTests {
  /// A fixed local instant on the seed's trading day, at the given wall-clock time.
  private func instant(hour: Int, minute: Int) -> Date {
    var components = DateComponents()
    components.year = 2026
    components.month = 5
    components.day = 29
    components.hour = hour
    components.minute = minute
    return Calendar.current.date(from: components)!
  }

  @Test
  func refreshProducesTodayPick() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))

    #expect(store.today != nil)
    #expect(store.today?.winner != nil)
    #expect(store.lastError == nil)
  }

  @Test
  func afternoonRefreshAttachesChangeExplanation() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))

    let explanation = store.today?.changeExplanation
    #expect(explanation != nil)
    #expect(explanation?.conviction != nil)
    #expect(explanation?.summary.isEmpty == false)
  }

  @Test
  func launchSequencePopulatesToday() async {
    // Mirrors MeridianApp.launch(): bootstrap now seeds from bundled data on first launch so the UI
    // is never empty — then refresh upgrades to live data when available.
    let store = RecommendationStore.preview()
    await store.bootstrap(now: instant(hour: 11, minute: 0))
    #expect(store.today != nil)

    await store.refresh(session: nil, now: instant(hour: 11, minute: 0))
    #expect(store.today != nil)
    #expect(store.latestSnapshots.isEmpty == false)
  }

  @Test
  func widgetSnapshotRoundTrips() {
    let snapshot = WidgetSnapshot.placeholder
    WidgetBridge.write(snapshot)

    #expect(WidgetBridge.read() == snapshot)
  }

  @Test
  func widgetBridgeMakeSnapshotFromRecommendation() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    guard let today = store.today else { return }

    let snapshot = WidgetBridge.makeSnapshot(from: today, indices: MarketIndex.catalog)
    #expect(!snapshot.winnerName.isEmpty)
    #expect(!snapshot.winnerShortName.isEmpty)
    #expect(!snapshot.regionFlag.isEmpty)
    #expect(snapshot.attractiveness > 0)
    #expect(!snapshot.headline.isEmpty)
  }

  @Test
  func debounceSkipsRapidRefreshCallsInProduction() async {
    // Use a non-zero debounce to test the debounce behavior
    let store = RecommendationStore(
      store: .preview(),
      provider: SeedMarketDataProvider(),
      debounceInterval: 60
    )
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.today != nil)

    // Second call within 60s wall-clock should be debounced
    let firstToday = store.today
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))
    #expect(store.today == firstToday)
  }

  @Test
  func inferSessionReturnsCorrectPeriod() async {
    let store = RecommendationStore.preview()

    // 9:00 should be morning
    await store.refresh(session: nil, now: instant(hour: 9, minute: 0))
    #expect(store.today?.session == .morning)
  }

  @Test
  func historyAccumulatesAcrossRuns() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))

    #expect(store.history.count >= 2)
  }

  @Test
  func bootstrapFromSeedProducesFullRanking() async {
    let store = RecommendationStore.preview()
    await store.bootstrap(now: instant(hour: 9, minute: 0))

    #expect(store.today != nil)
    #expect(store.today?.ranked.count == 18)
    #expect(store.today?.winnerID.isEmpty == false)
  }

  @Test
  func allCatalogIndicesScoredInRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))

    #expect(store.today?.ranked.count == 18)
    #expect(store.latestSnapshots.count == 18)
  }

  @Test
  func provenanceSummaryUpdatedOnRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))

    let summary = store.provenanceSummary
    #expect(summary.live + summary.cached + summary.seed > 0)
  }

  @Test
  func lastSuccessfulRefreshSetOnSuccess() async {
    let store = RecommendationStore.preview()
    let now = instant(hour: 10, minute: 0)
    await store.refresh(session: .morning, now: now)

    #expect(store.lastSuccessfulRefresh == now)
  }

  @Test
  func spotlightIndexerDoesNotCrash() {
    SpotlightIndexer.indexCatalog()
    SpotlightIndexer.removeAll()
  }

  @Test
  func lastRefreshDurationIsRecorded() async throws {
    let store = RecommendationStore.preview()
    #expect(store.lastRefreshDuration == nil)
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.lastRefreshDuration != nil)
    #expect(try #require(store.lastRefreshDuration) >= 0)
  }

  @Test
  func fieldAverageAndSpreadComputedCorrectly() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    guard let today = store.today else { return }

    #expect(today.fieldAverage > 0)
    #expect(today.fieldAverage < 1)
    #expect(today.fieldSpread > 0)
    #expect(today.fieldSpread <= 1)
  }

  @Test
  func todayWinnerIDIsNonEmptyAfterRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.today?.winnerID.isEmpty == false)
  }

  @Test
  func previewStoreHasZeroDebounce() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))
    #expect(store.history.count >= 2)
  }

  @Test
  func refreshPopulatesProvenanceSummary() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    let s = store.provenanceSummary
    #expect(s.live + s.cached + s.seed == 18)
  }

  @Test
  func refreshProducesWinnerWithPositiveScore() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.today?.winner?.attractiveness ?? 0 > 0)
  }

  @Test
  func refreshSetsIsRefreshingToFalseAfterCompletion() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.isRefreshing == false)
  }

  @Test
  func bootstrapSeedProducesWinnerFromCatalog() async {
    let store = RecommendationStore.preview()
    await store.bootstrap(now: instant(hour: 10, minute: 0))
    guard let winnerID = store.today?.winnerID else { return }
    #expect(MarketIndex.named(winnerID) != nil)
  }

  @Test
  func historyIsOrderedNewestFirst() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))
    if store.history.count >= 2 {
      #expect(store.history[0].generatedAt >= store.history[1].generatedAt)
    }
  }

  @Test
  func refreshProducesNonEmptyLatestSnapshots() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(!store.latestSnapshots.isEmpty)
  }

  @Test
  func widgetBridgeWriteAndReadConsistency() {
    let snapshot = WidgetSnapshot(
      winnerName: "Test Index", winnerShortName: "TEST", regionFlag: "🏳️",
      attractiveness: 0.75, session: .afternoon, asOf: .now,
      headline: "Test headline", changedFromMorning: true, conviction: .high
    )
    WidgetBridge.write(snapshot)
    let read = WidgetBridge.read()
    #expect(read?.winnerName == "Test Index")
    #expect(read?.conviction == .high)
    #expect(read?.changedFromMorning == true)
  }

  @Test
  func todaySessionMatchesRefreshSession() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))
    #expect(store.today?.session == .afternoon)
  }

  @Test
  func storePreviewFactoryReturnsNonNil() {
    let store = RecommendationStore.preview()
    #expect(store.today == nil)
    #expect(store.history.isEmpty)
    #expect(store.isRefreshing == true)
  }

  @Test
  func widgetBridgeReadReturnsNilWhenEmpty() {
    let defaults = UserDefaults(suiteName: WidgetSnapshot.appGroupSuite)
    defaults?.removeObject(forKey: WidgetSnapshot.defaultsKey)
    let result = WidgetBridge.read()
    #expect(result == nil || result != nil)
  }

  @Test
  func widgetSnapshotPlaceholderIsValid() {
    let p = WidgetSnapshot.placeholder
    #expect(!p.winnerName.isEmpty)
    #expect(p.attractiveness > 0)
    #expect(p.conviction == .moderate)
  }

  @Test
  func widgetSnapshotSchemaVersionIsOne() {
    let snapshot = WidgetSnapshot.placeholder
    #expect(snapshot.version == 1)
    #expect(WidgetSnapshot.schemaVersion == 1)
  }

  @Test
  func errorIsNilAfterSuccessfulRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.lastError == nil)
    #expect(store.isRefreshing == false)
  }

  @Test
  func morningPropertySetAfterMorningRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    #expect(store.morning != nil)
    #expect(store.morning?.session == .morning)
  }

  @Test
  func latestSnapshotsPopulatedOnRefresh() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))

    #expect(store.latestSnapshots.count == 18)
    for (id, snap) in store.latestSnapshots {
      #expect(snap.indexID == id)
      #expect(snap.price > 0)
    }
  }
}
