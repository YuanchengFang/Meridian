import Foundation
import MeridianModels

/// Reads the tiny `WidgetSnapshot` payload the app writes into the shared App Group container after each
/// run. The widget extension does not link `MeridianServices` (where `WidgetBridge` lives — see the target
/// dependencies in `project.yml`), so it reads the same App Group `UserDefaults` entry directly here.
///
/// Suite name and storage key come from `WidgetSnapshot` (MeridianModels), the single source of truth
/// shared with `MeridianServices.WidgetBridge`, so the reader and writer can never drift apart.
enum WidgetSnapshotReader {
  /// The latest snapshot, or `nil` when nothing has been written yet.
  static func read() -> WidgetSnapshot? {
    guard
      let defaults = UserDefaults(suiteName: WidgetSnapshot.appGroupSuite),
      let data = defaults.data(forKey: WidgetSnapshot.defaultsKey)
    else { return nil }
    return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
  }
}
