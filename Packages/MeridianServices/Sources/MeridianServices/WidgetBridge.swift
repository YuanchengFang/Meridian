import Foundation
import MeridianModels
#if canImport(WidgetKit)
  import WidgetKit
#endif

/// Bridges the latest pick into the shared App Group so the Home- and Lock-screen widgets can render it
/// without touching SwiftData or the engine. The payload is a tiny `Codable` `WidgetSnapshot`, stored in
/// the App Group `UserDefaults` suite. Reads are best-effort: a missing or corrupt payload simply yields
/// `nil`, and the widget falls back to `WidgetSnapshot.placeholder`. The suite name and key are owned by
/// `WidgetSnapshot` (in MeridianModels) so the widget reader and this writer share one source of truth.
public enum WidgetBridge {
  /// Persist the latest snapshot into the App Group and ask WidgetKit to refresh. No-op if the suite is
  /// unavailable or encoding fails. UserDefaults writes are atomic at the key level.
  public static func write(_ snapshot: WidgetSnapshot) {
    guard let defaults = UserDefaults(suiteName: WidgetSnapshot.appGroupSuite) else { return }
    guard let data = try? JSONEncoder().encode(snapshot) else { return }
    defaults.set(data, forKey: WidgetSnapshot.defaultsKey)
    defaults.synchronize()
    #if canImport(WidgetKit)
      WidgetCenter.shared.reloadAllTimelines()
    #endif
  }

  /// The latest snapshot the app wrote, or `nil` if none has been written yet.
  public static func read() -> WidgetSnapshot? {
    guard let defaults = UserDefaults(suiteName: WidgetSnapshot.appGroupSuite),
          let data = defaults.data(forKey: WidgetSnapshot.defaultsKey)
    else { return nil }
    return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
  }

  /// Build the small widget payload from a full recommendation and the index catalog. Pulls the display
  /// name / flag from the matching `MarketIndex`, the score and rationale from the winning result, and the
  /// "changed" mark + conviction from the change explanation when present.
  static func makeSnapshot(from recommendation: Recommendation, indices: [MarketIndex]) -> WidgetSnapshot {
    let index = indices.first { $0.id == recommendation.winnerID }
    let winner = recommendation.winner
    let explanation = recommendation.changeExplanation

    let headline = winner?.leadingFactor?.detail
      ?? explanation?.summary
      ?? "A balanced read across the field."

    return WidgetSnapshot(
      winnerName: index?.name ?? recommendation.winnerID,
      winnerShortName: index?.shortName ?? recommendation.winnerID,
      regionFlag: index?.region.flag ?? "",
      attractiveness: winner?.attractiveness ?? 0,
      session: recommendation.session,
      asOf: recommendation.generatedAt,
      headline: headline,
      changedFromMorning: explanation?.changed ?? false,
      conviction: explanation?.conviction ?? .moderate
    )
  }
}
