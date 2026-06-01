import Foundation
import MeridianModels

/// Loads the bundled seed dataset and yields snapshots with `provenance == .seed`. This is the guaranteed
/// offline floor: it never reaches the network and always succeeds once the resource is bundled.
public struct SeedMarketDataProvider: MarketDataProviding {
  public init() {}

  /// Decodes the bundled `seed.json` from `Bundle.module`.
  public static func loadSeed() throws -> SeedDataset {
    guard let url = Bundle.module.url(forResource: "seed", withExtension: "json") else {
      throw MarketDataError.unavailable
    }
    do {
      let data = try Data(contentsOf: url)
      return try JSONDecoder().decode(SeedDataset.self, from: data)
    } catch is DecodingError {
      throw MarketDataError.decodingFailed
    } catch {
      throw MarketDataError.unavailable
    }
  }

  public func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot] {
    let seed = try Self.loadSeed()
    let asOf = Self.asOf(for: session, on: date)
    return seed.indices.map { entry in
      let f = entry.fundamentals(for: session)
      return IndexSnapshot(
        indexID: entry.indexID,
        asOf: asOf,
        price: f.price,
        closeHistory: entry.closeHistory,
        cape: f.cape,
        trailingPE: f.trailingPE,
        dividendYield: f.dividendYield,
        tenYearYield: f.tenYearYield,
        tenYearYieldPrior: f.tenYearYieldPrior,
        provenance: .seed
      )
    }
  }

  /// The run's scheduled wall-clock time on `date` in the device's local calendar.
  static func asOf(for session: RunSession, on date: Date) -> Date {
    var calendar = Calendar.current
    calendar.timeZone = .current
    return calendar.date(
      bySettingHour: session.scheduledHour,
      minute: session.scheduledMinute,
      second: 0,
      of: date
    ) ?? date
  }
}
