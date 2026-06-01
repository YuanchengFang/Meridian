import Foundation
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
  func afternoonRefreshExplainsTheChange() async {
    let store = RecommendationStore.preview()
    await store.refresh(session: .morning, now: instant(hour: 10, minute: 0))
    await store.refresh(session: .afternoon, now: instant(hour: 14, minute: 30))

    let explanation = store.today?.changeExplanation
    #expect(explanation != nil)
    #expect(explanation?.changed == true)
    #expect(explanation?.drivers.isEmpty == false)
  }

  @Test
  func launchSequencePopulatesToday() async {
    // Mirrors MeridianApp.launch(): bootstrap hydrates persisted state (empty here), then refresh
    // computes the current run — so the UI is never left empty.
    let store = RecommendationStore.preview()
    await store.bootstrap(now: instant(hour: 11, minute: 0))
    #expect(store.today == nil) // load-only: nothing persisted yet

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
}
