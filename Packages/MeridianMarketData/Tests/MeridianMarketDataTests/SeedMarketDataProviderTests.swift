import Foundation
import MeridianEngine
import MeridianModels
import Testing
@testable import MeridianMarketData

@Suite("Seed dataset & provider")
struct SeedMarketDataProviderTests {
  @Test("Bundled seed decodes with the full catalog")
  func decodesSeed() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    #expect(seed.schemaVersion == 1)
    #expect(seed.indices.count == 18)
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

    #expect(morning.count == 18)
    #expect(afternoon.count == 18)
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

  @Test("Every seed index has at least 200 close history entries for trend factor")
  func seedHistoryLength() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    for entry in seed.indices {
      #expect(
        entry.closeHistory.count >= 200,
        "\(entry.indexID) has only \(entry.closeHistory.count) history entries (need >= 200)"
      )
    }
  }

  @Test("Seed index IDs match the catalog exactly — no extras, no missing")
  func seedCatalogAlignment() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    let seededIDs = Set(seed.indices.map(\.indexID))
    let catalogIDs = Set(MarketIndex.catalog.map(\.id))
    let missing = catalogIDs.subtracting(seededIDs)
    let extra = seededIDs.subtracting(catalogIDs)
    #expect(missing.isEmpty, "Catalog indices missing from seed: \(missing)")
    #expect(extra.isEmpty, "Seed indices not in catalog: \(extra)")
  }

  @Test("Seed prices are positive and reasonable")
  func seedPricesValid() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    for entry in seed.indices {
      #expect(entry.morning.price > 0, "\(entry.indexID) morning price must be positive")
      #expect(entry.afternoon.price > 0, "\(entry.indexID) afternoon price must be positive")
    }
  }

  @Test("Scoring seed data produces non-zero attractiveness for all indices")
  func seedScoringProducesResults() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)
    let snapshots = try await provider.snapshots(for: .morning, on: date)

    for snap in snapshots {
      guard let index = MarketIndex.named(snap.indexID) else { continue }
      let result = RecommendationEngine.score(index: index, snapshot: snap)
      #expect(
        result.attractiveness > 0,
        "\(snap.indexID) should have non-zero attractiveness from seed data"
      )
      #expect(
        !result.factors.isEmpty,
        "\(snap.indexID) should have at least one scored factor"
      )
    }
  }

  @Test("Morning and afternoon snapshots differ in price")
  func morningAfternoonPricesDiffer() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)
    let morning = try await provider.snapshots(for: .morning, on: date)
    let afternoon = try await provider.snapshots(for: .afternoon, on: date)

    var diffCount = 0
    for mSnap in morning {
      if let aSnap = afternoon.first(where: { $0.indexID == mSnap.indexID }) {
        if mSnap.price != aSnap.price { diffCount += 1 }
      }
    }
    #expect(diffCount > 0, "At least some indices should have different morning/afternoon prices")
  }

  @Test("SeedMarketDataProvider always returns seed provenance")
  func seedProvenance() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)
    let snapshots = try await provider.snapshots(for: .morning, on: date)
    for snap in snapshots {
      #expect(snap.provenance == .seed)
    }
  }

  @Test("Seed has valid asOfDate format yyyy-MM-dd")
  func seedAsOfDateFormat() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    let parts = seed.asOfDate.split(separator: "-")
    #expect(parts.count == 3)
    #expect(parts[0].count == 4)
  }

  @Test("FundamentalsReference fallback returns non-nil for unknown ID")
  func fundamentalsFallback() {
    let fallback = FundamentalsReference.lookup("nonexistent_index")
    #expect(fallback.tenYearYield > 0)
  }

  @Test("Seed morning and afternoon have same closeHistory")
  func seedSharedHistory() async throws {
    let provider = SeedMarketDataProvider()
    let date = Date(timeIntervalSince1970: 1_748_476_800)
    let morning = try await provider.snapshots(for: .morning, on: date)
    let afternoon = try await provider.snapshots(for: .afternoon, on: date)
    for mSnap in morning {
      if let aSnap = afternoon.first(where: { $0.indexID == mSnap.indexID }) {
        #expect(mSnap.closeHistory == aSnap.closeHistory)
      }
    }
  }

  @Test("FundamentalsReference has entries for all seed indices")
  func fundamentalsForAllSeed() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    for entry in seed.indices {
      let ref = FundamentalsReference.lookup(entry.indexID)
      #expect(ref.tenYearYield > 0, "\(entry.indexID) should have non-zero 10y yield")
    }
  }

  @Test("All seed entries have non-empty indexID")
  func seedEntryIDs() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    for entry in seed.indices {
      #expect(!entry.indexID.isEmpty)
    }
  }

  @Test("Seed asOfDate is a valid date string")
  func seedAsOfDate() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    #expect(!seed.asOfDate.isEmpty)
    #expect(seed.asOfDate.contains("-"))
  }

  @Test("Seed schemaVersion is 1")
  func seedSchemaVersion() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    #expect(seed.schemaVersion == 1)
  }

  @Test("Close history values are all positive")
  func closeHistoryPositive() throws {
    let seed = try SeedMarketDataProvider.loadSeed()
    for entry in seed.indices {
      for (i, close) in entry.closeHistory.enumerated() {
        #expect(close > 0, "\(entry.indexID) closeHistory[\(i)] = \(close) is not positive")
      }
    }
  }
}
