import Foundation
import MeridianModels
import Testing
@testable import MeridianMarketData

@Suite("Seed dataset & provider")
struct SeedMarketDataProviderTests {
  @Test("Bundled seed decodes with the full catalog")
  func decodesSeed() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    #expect(seed.schemaVersion == 1)
    #expect(seed.indices.count == 10)
    // Every catalog index is represented.
    let seededIDs = Set(seed.indices.map(\.indexID))
    let catalogIDs = Set(MarketIndex.catalog.map(\.id))
    #expect(seededIDs == catalogIDs)
  }

  @Test("Both runs yield a snapshot per index with seed provenance")
  func bothRunsPresent() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800) // 2026-05-29 (arbitrary local day)

    let morning = try await provider.snapshots(for: .morning, on: date)
    let afternoon = try await provider.snapshots(for: .afternoon, on: date)

    #expect(morning.count == 10)
    #expect(afternoon.count == 10)
    #expect(morning.allSatisfy { $0.provenance == .seed })
    #expect(afternoon.allSatisfy { $0.provenance == .seed })
  }

  @Test("HSI price flips between the morning and afternoon runs")
  func hsiPriceDiffersIntraday() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)

    let morning = try await provider.snapshots(for: .morning, on: date)
    let afternoon = try await provider.snapshots(for: .afternoon, on: date)

    let morningHSI = try #require(morning.first { $0.indexID == "hsi" })
    let afternoonHSI = try #require(afternoon.first { $0.indexID == "hsi" })

    #expect(morningHSI.price != afternoonHSI.price)
    // closeHistory is shared across runs (daily closes don't move intraday).
    #expect(morningHSI.closeHistory == afternoonHSI.closeHistory)
  }

  @Test("asOf carries the run's scheduled local time on the trading day")
  func asOfUsesScheduledTime() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)
    let snapshots = try await provider.snapshots(for: .afternoon, on: date)
    let snapshot = try #require(snapshots.first)

    var calendar = Calendar.current
    calendar.timeZone = .current
    let comps = calendar.dateComponents([.hour, .minute], from: snapshot.asOf)
    #expect(comps.hour == RunSession.afternoon.scheduledHour)
    #expect(comps.minute == RunSession.afternoon.scheduledMinute)
  }
}
