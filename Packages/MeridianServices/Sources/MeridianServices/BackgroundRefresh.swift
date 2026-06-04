import Foundation
#if os(iOS)
  import BackgroundTasks
#endif

/// Thin wrapper around `BGTaskScheduler` for Meridian's background refresh. The app registers a handler at
/// launch and submits a request; when the system grants runtime, the handler runs the same async refresh
/// the foreground uses, then marks the task complete. The `BackgroundTasks` framework is iOS-only, so the
/// scheduling calls are compiled in only on iOS — the public surface is identical everywhere, which keeps
/// the host-toolchain test build happy.
public enum BackgroundRefresh {
  /// The task identifier declared in `Info.plist` (`BGTaskSchedulerPermittedIdentifiers`).
  public nonisolated static let taskID = "com.fyc.meridian.refresh"

  /// Register the launch handler. Call once, early in app launch, before the app finishes launching.
  public static func register(handler: @escaping @Sendable () async -> Void) {
    #if os(iOS)
      BGTaskScheduler.shared.register(forTaskWithIdentifier: taskID, using: nil) { task in
        let box = UncheckedBox(task)
        let guardOnce = CompletionGuard()
        let work = Task {
          await handler()
          if guardOnce.claim() { box.value.setTaskCompleted(success: true) }
        }
        task.expirationHandler = {
          work.cancel()
          if guardOnce.claim() { box.value.setTaskCompleted(success: false) }
        }
        // Always re-schedule regardless of success or failure
        schedule()
      }
    #endif
  }

  /// Submit a request for the next background refresh, no earlier than an hour from now.
  public nonisolated static func schedule() {
    #if os(iOS)
      let request = BGAppRefreshTaskRequest(identifier: taskID)
      request.earliestBeginDate = Date(timeIntervalSinceNow: 60 * 60)
      do {
        try BGTaskScheduler.shared.submit(request)
      } catch {
        print("[Meridian] Background refresh schedule failed: \(error.localizedDescription)")
      }
    #endif
  }
}

/// Carries a non-`Sendable` `BGTask` across the concurrency boundary into the completion `Task`.
///
/// Safety argument: `BGTaskScheduler` dispatches the handler exactly once per grant, on the main queue.
/// The `Task` spawned inside that handler captures this box and calls `setTaskCompleted` at most once
/// (guarded by `CompletionGuard`). The expirationHandler is the only other accessor, also guarded.
/// No concurrent mutation occurs because `value` is `let`.
private final class UncheckedBox<Value>: @unchecked Sendable {
  let value: Value
  init(_ value: Value) {
    self.value = value
  }
}

/// Ensures a `BGTask` is completed exactly once even if the work finishes and the expiration handler fire
/// around the same time. `claim()` returns `true` to exactly one caller.
private final class CompletionGuard: @unchecked Sendable {
  private let lock = NSLock()
  private var done = false
  func claim() -> Bool {
    lock.lock()
    defer { lock.unlock() }
    if done { return false }
    done = true
    return true
  }
}
