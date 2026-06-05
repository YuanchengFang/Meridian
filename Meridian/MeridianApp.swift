import MeridianDesignSystem
import MeridianFeatures
import MeridianServices
import SwiftUI

/// The composition root for Meridian.
///
/// The store is created lazily (on the first `.task`) rather than in `init()` so that SwiftData's
/// `ModelContainer` setup doesn't block the main thread before the view tree renders. During that brief
/// window, the user sees the cream launch screen — not a blank white window.
@main
@MainActor
struct MeridianApp: App {
  @Environment(\.scenePhase) private var scenePhase
  @State private var store: RecommendationStore?

  var body: some Scene {
    WindowGroup {
      Group {
        if let store {
          RootView()
            .environment(store)
        } else {
          loadingView
        }
      }
      .task {
        guard store == nil else { return }
        let s = (try? RecommendationStore.live()) ?? .preview()
        BackgroundRefresh.register {
          await s.refresh(session: nil, now: .now)
        }

        let now = Date.now
        await s.bootstrap(now: now)
        await s.refresh(session: nil, now: now)
        BackgroundRefresh.schedule()

        // Set store LAST so the view tree only switches to RootView after data is ready.
        // Setting it earlier would cancel this .task via a view-identity change.
        store = s
        SpotlightIndexer.indexCatalog()

        // Defer notification prompt slightly so the user sees the app first
        let notifications = NotificationScheduler()
        if await notifications.isAuthorized() {
          notifications.scheduleDailyRuns()
        } else if await notifications.requestAuthorization() {
          notifications.scheduleDailyRuns()
        }
      }
      .onChange(of: scenePhase) { _, newPhase in
        guard newPhase == .active, let store else { return }
        Task { await store.refresh(session: nil, now: .now) }
      }
    }
  }

  private var loadingView: some View {
    ZStack {
      Color.appBackground.ignoresSafeArea()
      VStack(spacing: 16) {
        Text("Meridian")
          .font(.system(.largeTitle, design: .serif).weight(.bold))
          .foregroundStyle(Color.appInk)
        ProgressView()
          .tint(Color.appAccent)
      }
    }
  }
}
