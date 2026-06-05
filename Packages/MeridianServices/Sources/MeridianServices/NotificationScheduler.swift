import Foundation
import MeridianModels
import OSLog
import UserNotifications

private let logger = Logger(subsystem: "com.fyc.meridian", category: "Notifications")

/// Schedules the two daily local notifications that nudge the user to check Meridian's morning (10:00) and
/// afternoon (14:30) reads. Uses `UNCalendarNotificationTrigger`s so the system delivers them at the local
/// wall-clock time, repeating Monday–Friday only. Authorization is requested separately so the UI can drive
/// it.
@MainActor
public final class NotificationScheduler {
  private let center = UNUserNotificationCenter.current()

  public init() {}

  /// Ask the user for permission to post alerts and sounds. Returns whether it was granted.
  public func requestAuthorization() async -> Bool {
    await (try? center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
  }

  /// Check the current authorization status without prompting. Useful to sync UI toggle on appear.
  public func isAuthorized() async -> Bool {
    let settings = await center.notificationSettings()
    return settings.authorizationStatus == .authorized
  }

  /// (Re)schedule both daily runs at 10:00 and 14:30 local, weekdays only, replacing any previously
  /// scheduled ones. Schedules one notification per weekday per session (Mon-Fri = 10 requests).
  public func scheduleDailyRuns() {
    let identifiers = RunSession.allCases.flatMap { session in
      (2 ... 6).map { weekday in Self.identifier(for: session, weekday: weekday) }
    }
    center.removePendingNotificationRequests(withIdentifiers: identifiers)
    // Also remove legacy non-weekday identifiers
    let legacyIDs = RunSession.allCases.map { "com.fyc.meridian.run.\($0.rawValue)" }
    center.removePendingNotificationRequests(withIdentifiers: legacyIDs)

    for session in RunSession.allCases {
      for weekday in 2 ... 6 {
        var components = DateComponents()
        components.hour = session.scheduledHour
        components.minute = session.scheduledMinute
        components.weekday = weekday

        let content = UNMutableNotificationContent()
        content.title = "Meridian · \(session.label)"
        content.body = "Your \(session.timeLabel) read is ready — tap to see today's most attractive index."
        content.sound = .default

        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(
          identifier: Self.identifier(for: session, weekday: weekday),
          content: content,
          trigger: trigger
        )
        center.add(request)
      }
    }
    logger.info("Scheduled 10 weekday notifications (Mon-Fri × 2 sessions)")
  }

  private static func identifier(for session: RunSession, weekday: Int) -> String {
    "com.fyc.meridian.run.\(session.rawValue).wd\(weekday)"
  }
}
