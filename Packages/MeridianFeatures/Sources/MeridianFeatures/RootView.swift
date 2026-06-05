import MeridianDesignSystem
import SwiftUI

/// The app's root. Hosts a `NavigationStack` bound to a `Router` and shows `TodayView`. Expects a
/// `RecommendationStore` to already be in the environment (the app target injects it). The `Router` is
/// created here and shared with every screen through the environment so they can push destinations.
public struct RootView: View {
  @State private var router = Router()

  public init() {}

  public var body: some View {
    @Bindable var router = router
    NavigationStack(path: $router.path) {
      TodayView()
        .navigationDestination(for: RouterDestination.self) { destination in
          switch destination {
          case let .indexDetail(indexID):
            IndexDetailView(indexID: indexID)
          case let .compare(leftID, rightID):
            CompareView(leftID: leftID, rightID: rightID)
          case .marketOverview:
            MarketOverviewView()
          case .methodology:
            MethodologyView()
          case .history:
            HistoryView()
          case .settings:
            SettingsView()
          }
        }
    }
    .environment(router)
    .tint(Color.appAccent)
    .onOpenURL { url in
      router.handle(url: url)
    }
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      RootView()
    }
  }
#endif
