import Foundation
import MeridianModels
import OSLog

private let logger = Logger(subsystem: "com.fyc.meridian", category: "MarketData")

/// Fetches real-time prices from Sina Finance and historical closes from QQ Finance to build live
/// `IndexSnapshot`s. Fundamental data (PE, dividend yield, 10-year yield) that changes slowly is sourced
/// from a bundled reference table updated at app-release cadence.
///
/// **Graceful degradation:** Each network call is independent and best-effort. A failed price fetch leaves
/// that index out of the result set (the engine scores only what it gets); a failed history fetch falls
/// back to the seed's closeHistory. The caller (`RecommendationStore`) has further fallback to cache/seed.
public struct LiveMarketDataProvider: MarketDataProviding, @unchecked Sendable {
  private let urlSession: URLSession

  public init(session: URLSession? = nil) {
    if let session {
      urlSession = session
    } else {
      let config = URLSessionConfiguration.default
      config.waitsForConnectivity = true
      config.timeoutIntervalForResource = 30
      urlSession = URLSession(configuration: config)
    }
  }

  public func snapshots(for session: RunSession, on date: Date) async throws -> [IndexSnapshot] {
    async let prices = fetchSinaPrices()
    async let histories = fetchHistories()

    let priceMap: [String: Double]
    do {
      priceMap = try await prices
    } catch {
      // Propagate the underlying network error so the caller can surface it for diagnostics.
      throw error
    }
    let historyMap = await (try? histories) ?? [:]

    guard !priceMap.isEmpty else { throw MarketDataError.unavailable }

    let now = Self.asOf(session: session, on: date)
    var snapshots: [IndexSnapshot] = []

    let missingPrices = MarketIndex.catalog.map(\.id).filter { priceMap[$0] == nil }
    if !missingPrices.isEmpty {
      logger.info("Indices missing from live prices: \(missingPrices.joined(separator: ", "))")
    }
    let missingHistory = MarketIndex.catalog.map(\.id).filter { historyMap[$0] == nil }
    if !missingHistory.isEmpty {
      logger.info("Indices missing history: \(missingHistory.joined(separator: ", "))")
    }

    for index in MarketIndex.catalog {
      guard let price = priceMap[index.id] else { continue }
      let fundamentals = FundamentalsReference.lookup(index.id)
      let history = Self.scaledHistory(historyMap[index.id] ?? [], toMatch: price)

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

  // MARK: - Retry helper

  private func withRetry<T>(
    attempts: Int = 2,
    delay: Duration = .milliseconds(800),
    _ work: () async throws -> T
  ) async throws -> T {
    var lastError: Error = MarketDataError.unavailable
    for attempt in 0 ..< attempts {
      try Task.checkCancellation()
      do {
        return try await work()
      } catch is CancellationError {
        throw CancellationError()
      } catch {
        lastError = error
        if attempt < attempts - 1 {
          try await Task.sleep(for: delay)
        }
      }
    }
    throw lastError
  }

  // MARK: - Sina Finance (real-time prices)

  /// Sina Finance hq.sinajs.cn: returns a JavaScript-like var assignment per symbol.
  /// Format: `var hq_str_X="name,price,...";`
  private func fetchSinaPrices() async throws -> [String: Double] {
    try await withRetry {
      let symbols = SinaSymbols.all.map(\.sinaCode).joined(separator: ",")
      let url = URL(string: "https://hq.sinajs.cn/list=\(symbols)")!
      var request = URLRequest(url: url, timeoutInterval: 10)
      request.setValue("https://finance.sina.com.cn", forHTTPHeaderField: "Referer")
      request.setValue(
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
        forHTTPHeaderField: "User-Agent"
      )

      let (data, response) = try await urlSession.data(for: request)
      guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
        throw MarketDataError.unavailable
      }

      let gbkEncoding = CFStringConvertEncodingToNSStringEncoding(
        CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
      )
      let text = String(data: data, encoding: .utf8)
        ?? String(data: data, encoding: String.Encoding(rawValue: gbkEncoding))
        ?? String(decoding: data, as: UTF8.self)

      var prices: [String: Double] = [:]
      let lines = text.components(separatedBy: "\n")
      for mapping in SinaSymbols.all {
        guard let line = lines.first(where: { $0.contains(mapping.sinaCode) }) else { continue }
        guard let quoted = line.split(separator: "\"").dropFirst().first else { continue }
        let fields = quoted.split(separator: ",")
        guard fields.count > mapping.priceFieldIndex else { continue }
        if let priceField = Double(fields[mapping.priceFieldIndex]), priceField > 0 {
          prices[mapping.indexID] = priceField
        }
      }
      return prices
    }
  }

  // MARK: - QQ Finance (historical daily closes for 200-day MA)

  private func fetchHistories() async throws -> [String: [Double]] {
    try Task.checkCancellation()
    var result: [String: [Double]] = [:]
    let maxConcurrent = 4

    await withTaskGroup(of: (String, [Double])?.self) { group in
      var queued = 0
      var index = 0
      let mappings = HistorySymbols.all

      while index < mappings.count {
        if Task.isCancelled { break }
        while queued < maxConcurrent, index < mappings.count {
          let mapping = mappings[index]
          group.addTask {
            guard let closes = try? await fetchOneHistory(mapping: mapping) else { return nil }
            return (mapping.indexID, closes)
          }
          queued += 1
          index += 1
        }
        if let pair = await group.next() {
          queued -= 1
          guard let (id, closes) = pair else { continue }
          result[id] = closes
        }
      }

      for await pair in group {
        guard let (id, closes) = pair else { continue }
        result[id] = closes
      }
    }
    return result
  }

  /// Fetches 220-day close history from Tencent/QQ Finance proxy.
  private func fetchOneHistory(mapping: HistorySymbols.Mapping) async throws -> [Double] {
    try await withRetry {
      let urlString = "https://proxy.finance.qq.com/ifzqgtimg/appstock/app/newfqkline/get"
        + "?param=\(mapping.qqSymbol),day,,,220,qfq"
      guard let url = URL(string: urlString) else { throw MarketDataError.unavailable }
      var request = URLRequest(url: url, timeoutInterval: 15)
      request.setValue(
        "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
        forHTTPHeaderField: "User-Agent"
      )

      let (data, response) = try await urlSession.data(for: request)
      guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
        throw MarketDataError.unavailable
      }

      guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let dataDict = json["data"] as? [String: Any],
            let symbolData = dataDict[mapping.qqSymbol] as? [String: Any],
            let klines = symbolData["day"] as? [[Any]] else {
        if data.isEmpty { return [] }
        throw MarketDataError.unavailable
      }

      // Each kline: [date, open, close, high, low, volume]
      return klines.compactMap { fields in
        guard fields.count >= 3 else { return nil }
        if let close = fields[2] as? String {
          return Double(close)
        } else if let close = fields[2] as? Double {
          return close
        }
        return nil
      }
    }
  }

  // MARK: - Helpers

  /// When history comes from a proxy ETF (e.g. Nikkei ETF instead of the index itself), the absolute
  /// values differ by a large factor. Scale the entire series so the last value matches the live price,
  /// preserving the trend shape and making MA200 approximately correct.
  ///
  /// The threshold (>3x or <0.33x) balances between ETF-to-index magnitude differences (typically 10-1000x)
  /// and legitimate intraday price moves (rarely >2x for any tracked index). The scaling preserves the
  /// relative shape but may shift the MA200 crossover point slightly.
  private static func scaledHistory(_ history: [Double], toMatch livePrice: Double) -> [Double] {
    guard let last = history.last, last > 0 else { return history }
    let ratio = livePrice / last
    guard ratio > 3 || ratio < 0.33 else { return history }
    return history.map { $0 * ratio }
  }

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

  static let all: [Mapping] = [
    Mapping(indexID: "spx", sinaCode: "int_sp500", priceFieldIndex: 1),
    Mapping(indexID: "ndx", sinaCode: "int_nasdaq", priceFieldIndex: 1),
    Mapping(indexID: "dji", sinaCode: "int_dji", priceFieldIndex: 1),
    Mapping(indexID: "csi300", sinaCode: "s_sh000300", priceFieldIndex: 1),
    Mapping(indexID: "hsi", sinaCode: "int_hangseng", priceFieldIndex: 1),
    Mapping(indexID: "n225", sinaCode: "int_nikkei", priceFieldIndex: 1),
    Mapping(indexID: "ftse", sinaCode: "int_ftse", priceFieldIndex: 1),
    Mapping(indexID: "dax", sinaCode: "int_dax", priceFieldIndex: 1),
    Mapping(indexID: "nifty", sinaCode: "int_nifty", priceFieldIndex: 1),
    Mapping(indexID: "stoxx", sinaCode: "int_stoxx50", priceFieldIndex: 1),
    Mapping(indexID: "sse", sinaCode: "s_sh000001", priceFieldIndex: 1),
    Mapping(indexID: "szse", sinaCode: "s_sz399001", priceFieldIndex: 1),
    Mapping(indexID: "chinext", sinaCode: "s_sz399006", priceFieldIndex: 1),
    Mapping(indexID: "sse50", sinaCode: "s_sh000016", priceFieldIndex: 1),
    Mapping(indexID: "csi500", sinaCode: "s_sh000905", priceFieldIndex: 1),
    Mapping(indexID: "cni2000", sinaCode: "s_sz399303", priceFieldIndex: 1),
    Mapping(indexID: "csinewenergy", sinaCode: "s_sz399808", priceFieldIndex: 1),
    Mapping(indexID: "goldetf", sinaCode: "sh518880", priceFieldIndex: 3)
  ]
}

/// QQ Finance proxy symbols for historical K-line data.
private enum HistorySymbols {
  struct Mapping {
    let indexID: String
    let qqSymbol: String
  }

  static let all: [Mapping] = [
    Mapping(indexID: "spx", qqSymbol: "us.INX"),
    Mapping(indexID: "ndx", qqSymbol: "usNDX"),
    Mapping(indexID: "dji", qqSymbol: "usDJI"),
    Mapping(indexID: "csi300", qqSymbol: "sh000300"),
    Mapping(indexID: "hsi", qqSymbol: "hkHSI"),
    Mapping(indexID: "ftse", qqSymbol: "ukUKX"),
    Mapping(indexID: "dax", qqSymbol: "sh513030"),
    Mapping(indexID: "nifty", qqSymbol: "sh164824"),
    Mapping(indexID: "stoxx", qqSymbol: "sh513600"),
    Mapping(indexID: "n225", qqSymbol: "sh513520"),
    Mapping(indexID: "sse", qqSymbol: "sh000001"),
    Mapping(indexID: "szse", qqSymbol: "sz399001"),
    Mapping(indexID: "chinext", qqSymbol: "sz399006"),
    Mapping(indexID: "sse50", qqSymbol: "sh000016"),
    Mapping(indexID: "csi500", qqSymbol: "sh000905"),
    Mapping(indexID: "cni2000", qqSymbol: "sz399303"),
    Mapping(indexID: "csinewenergy", qqSymbol: "sz399808"),
    Mapping(indexID: "goldetf", qqSymbol: "sh518880")
  ]
}
