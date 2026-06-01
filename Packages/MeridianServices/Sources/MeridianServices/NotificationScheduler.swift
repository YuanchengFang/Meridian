import Foundation
import MeridianModels
import UserNotifications

/// Schedules the two daily local notifications that nudge the user to check Meridian's morning (10:00) and
/// afternoon (14:30) reads. Uses `UNCalendarNotificationTrigger`s so the system delivers them at the local
/// wall-clock time, repeating each day. Authorization is requested separately so the UI can drive it.
@MainActor
public final class NotificationScheduler {
  private let center = UNUserNotificationCenter.current()

  public init() {}

  /// Ask the user for permission to post alerts and sounds. Returns whether it was granted.
  public func requestAuthorization() async -> Bool {
    await (try? center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
  }

  /// (Re)schedule both daily runs at 10:00 and 14:30 local, replacing any previously scheduled ones.
  public func scheduleDailyRuns() {
    let identifiers = RunSession.allCases.map(Self.identifier(for:))
    center.removePendingNotificationRequests(withIdentifiers: identifiers)

    for session in RunSession.allCases {
      var components = DateComponents()
      components.hour = session.scheduledHour
      components.minute = session.scheduledMinute

      let content = UNMutableNotificationContent()
      content.title = "Meridian · \(session.label)"
      content.body = "Today's \(session.timeLabel) read is ready."
      content.sound = .default

      let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
      let request = UNNotificationRequest(
        identifier: Self.identifier(for: session),
        content: content,
        trigger: trigger
      )
      center.add(request)
    }
  }

  private static func identifier(for session: RunSession) -> String {
    "com.fyc.meridian.run.\(session.rawValue)"
  }
}
