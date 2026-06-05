import Foundation

/// Determines whether any tracked market is likely open at a given moment. Used by the UI to hint
/// that data may be stale (weekend/holiday) vs actively updating. This is approximate — it checks
/// broad weekday hours rather than exact exchange schedules per region.
public enum MarketHours {
  /// Whether at least one major tracked market is likely open right now.
  public static func isAnyMarketOpen(at date: Date = .now) -> Bool {
    let calendar = Calendar.current
    let weekday = calendar.component(.weekday, from: date)
    // Saturday (7) and Sunday (1) — no major market open
    if weekday == 1 || weekday == 7 { return false }
    let hour = calendar.component(.hour, from: date)
    // Very rough: at least one market is open 9:00–23:00 local on weekdays
    // (covers Asia morning through US evening in most timezones)
    return (9 ... 22).contains(hour)
  }

  /// A simple label for the market status: "Markets open" or "Markets closed".
  public static func statusLabel(at date: Date = .now) -> String {
    isAnyMarketOpen(at: date)
      ? String(localized: "Markets open", bundle: .module)
      : String(localized: "Markets closed", bundle: .module)
  }
}
