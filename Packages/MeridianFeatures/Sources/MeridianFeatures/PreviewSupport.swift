#if DEBUG
  import MeridianServices
  import SwiftUI

  /// Wraps a screen with an in-memory `RecommendationStore` (and `Router`) for `#Preview` blocks,
  /// bootstrapping
  /// it from the bundled seed so the canvas shows real content rather than the empty state. Lives only in
  /// debug builds.
  struct PreviewHost<Content: View>: View {
    @State private var store = RecommendationStore.preview()
    @State private var router = Router()
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
      self.content = content
    }

    var body: some View {
      content()
        .environment(store)
        .environment(router)
        .task { await store.bootstrap(now: .now) }
    }
  }
#endif
