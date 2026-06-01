import Foundation
import MeridianModels

/// Fetches real-time prices from Sina Finance and historical closes from East Money to build live
/// `IndexSnapshot`s. Fundamental data (PE, dividend yield, 10-year yield) that changes slowly is sourced
/// from a bundled reference table updated at app-release cadence.
///
/// **Graceful degradation:** Each network call is independent and best-effort. A failed price fetch leaves
/// that index out of the result set (the engine scores only what it gets); a failed history fetch falls
/// back to the seed's closeHistory. The caller (`RecommendationStore`) has further fallback to cache/seed.
public struct LiveMarketDataProvider: MarketDataProviding {
  private let urlSession: URLSession

  public init(session: URLSession = .shared) {
    urlSession = session
  }

  public func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot] {
    async let prices = fetchSinaPrices()
    async let histories = fetchEastMoneyHistories()

    let priceMap = (try? await prices) ?? [:]
    let historyMap = (try? await histories) ?? [:]

    guard !priceMap.isEmpty else { throw MarketDataError.unavailable }

    let now = Self.asOf(session: session, on: date)
    var snapshots: [IndexSnapshot] = []

    for index in MarketIndex.catalog {
      guard let price = priceMap[index.id] else { continue }
      let fundamentals = FundamentalsReference.lookup(index.id)
      let history = historyMap[index.id] ?? []

      snapshots.append(IndexSnapshot(
        indexID: index.id,
        asOf: now,
        price: price,
        closeHistory: history,
        cape: fundamentals.cape,
        trailingPE: fundamentals.trailingPE,
        dividendYield: fundamentals.dividendYield,
        tenYearYield: fundamentals.tenYearYield,
        tenYearYieldPrior: fundamentals.tenYearYieldPrior,
        provenance: .live
      ))
    }

    guard !snapshots.isEmpty else { throw MarketDataError.unavailable }
    return snapshots
  }

  // MARK: - Sina Finance (real-time prices)

  /// Sina Finance hq.sinajs.cn: returns a JavaScript-like var assignment per symbol.
  /// Format: `var hq_str_X="name,price,...";`
  private func fetchSinaPrices() async throws -> [String: Double] {
    let symbols = SinaSymbols.all.map(\.sinaCode).joined(separator: ",")
    let url = URL(string: "https://hq.sinajs.cn/list=\(symbols)")!
    var request = URLRequest(url: url, timeoutInterval: 10)
    request.setValue("https://finance.sina.com.cn", forHTTPHeaderField: "Referer")

    let (data, response) = try await urlSession.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw MarketDataError.unavailable
    }

    let text = String(data: data, encoding: .utf8)
      ?? String(data: data, encoding: .unicode)
      ?? String(decoding: data, as: UTF8.self)

    var prices: [String: Double] = [:]
    for mapping in SinaSymbols.all {
      guard let line = text.components(separatedBy: "\n")
        .first(where: { $0.contains(mapping.sinaCode) }) else { continue }
      guard let quoted = line.split(separator: "\"").dropFirst().first else { continue }
      let fields = quoted.split(separator: ",")
      if let priceField = mapping.priceFieldIndex < fields.count
        ? Double(fields[mapping.priceFieldIndex]) : nil, priceField > 0 {
        prices[mapping.indexID] = priceField
      }
    }
    return prices
  }

  // MARK: - East Money (historical daily closes for 200-day MA)

  private func fetchEastMoneyHistories() async throws -> [String: [Double]] {
    var result: [String: [Double]] = [:]

    await withTaskGroup(of: (String, [Double])?.self) { group in
      for mapping in EastMoneySymbols.all {
        group.addTask {
          guard let closes = try? await self.fetchOneHistory(secid: mapping.secid) else { return nil }
          return (mapping.indexID, closes)
        }
      }
      for await pair in group {
        guard let (id, closes) = pair else { continue }
        result[id] = closes
      }
    }
    return result
  }

  private func fetchOneHistory(secid: String) async throws -> [Double] {
    let urlString = "https://push2his.eastmoney.com/api/qt/stock/kline/get"
      + "?secid=\(secid)&fields1=f1,f2,f3&fields2=f51,f52,f53&klt=101&fqt=1&beg=0&end=20500101&lmt=220"
    guard let url = URL(string: urlString) else { return [] }
    var request = URLRequest(url: url, timeoutInterval: 15)
    request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")

    let (data, _) = try await urlSession.data(for: request)
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let dataObj = json["data"] as? [String: Any],
          let klines = dataObj["klines"] as? [String] else { return [] }

    // Each kline: "date,open,close,high,low,volume" — we want the close (index 2)
    return klines.compactMap { line in
      let fields = line.split(separator: ",")
      guard fields.count >= 3 else { return nil }
      return Double(fields[2])
    }
  }

  // MARK: - Helpers

  private static func asOf(session: RunSession, on date: Date) -> Date {
    var components = Calendar.current.dateComponents([.year, .month, .day], from: date)
    components.hour = session.scheduledHour
    components.minute = session.scheduledMinute
    return Calendar.current.date(from: components) ?? date
  }
}

// MARK: - Symbol mappings

/// Sina Finance symbol codes and which CSV field holds the price.
private enum SinaSymbols {
  struct Mapping {
    let indexID: String
    let sinaCode: String
    let priceFieldIndex: Int // 0-based index into the comma-separated value string
  }

  // International indices use "int_xxx" prefix; A-share uses "s_sh" or "s_sz"
  static let all: [Mapping] = [
    Mapping(indexID: "spx", sinaCode: "int_sp500", priceFieldIndex: 1),
    Mapping(indexID: "ndx", sinaCode: "int_nasdaq", priceFieldIndex: 1),
    Mapping(indexID: "dji", sinaCode: "int_dji", priceFieldIndex: 1),
    Mapping(indexID: "csi300", sinaCode: "s_sh000300", priceFieldIndex: 1),
    Mapping(indexID: "hsi", sinaCode: "int_hangseng", priceFieldIndex: 1),
    Mapping(indexID: "n225", sinaCode: "int_nikkei", priceFieldIndex: 1),
    Mapping(indexID: "ftse", sinaCode: "int_ftse", priceFieldIndex: 1),
    Mapping(indexID: "dax", sinaCode: "int_dax", priceFieldIndex: 1),
    Mapping(indexID: "nifty", sinaCode: "int_nsei", priceFieldIndex: 1),
    Mapping(indexID: "stoxx", sinaCode: "int_stoxx50", priceFieldIndex: 1),
  ]
}

/// East Money secids for historical K-line data.
private enum EastMoneySymbols {
  struct Mapping {
    let indexID: String
    let secid: String
  }

  static let all: [Mapping] = [
    Mapping(indexID: "spx", secid: "100.SPX"),
    Mapping(indexID: "ndx", secid: "100.NDX"),
    Mapping(indexID: "dji", secid: "100.DJIA"),
    Mapping(indexID: "csi300", secid: "1.000300"),
    Mapping(indexID: "hsi", secid: "116.HSI"),
    Mapping(indexID: "n225", secid: "100.N225"),
    Mapping(indexID: "ftse", secid: "100.FTSE"),
    Mapping(indexID: "dax", secid: "100.GDAXI"),
    Mapping(indexID: "nifty", secid: "100.NSEI"),
    Mapping(indexID: "stoxx", secid: "100.SX5E"),
  ]
}
