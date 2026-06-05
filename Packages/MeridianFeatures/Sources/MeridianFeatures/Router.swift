import Foundation

/// The destinations the app can navigate to from the Today screen. `Hashable` so it can drive a
/// `NavigationStack` path; `Sendable` because it is a plain value passed across the UI.
public enum RouterDestination: Hashable, Sendable {
  case indexDetail(indexID: String)
  case compare(leftID: String, rightID: String)
  case marketOverview
  case methodology
  case history
  case settings
}

/// The app's navigation model. A single `@Observable` owning the `NavigationStack` path, injected through
/// the environment so any screen can push without threading bindings by hand.
@MainActor
@Observable
public final class Router {
  /// The current navigation stack. Empty means the root (Today) is showing.
  public var path: [RouterDestination]

  public init() {
    path = []
  }

  /// Push a destination onto the stack.
  public func push(_ d: RouterDestination) {
    path.append(d)
  }

  /// Reset navigation to root (Today screen).
  public func popToRoot() {
    path.removeAll()
  }

  /// Handle a deep link URL (e.g. "meridian://today", "meridian://index/spx").
  public func handle(url: URL) {
    guard url.scheme == "meridian" else { return }
    switch url.host(percentEncoded: false) {
    case "today":
      popToRoot()
    case "index":
      let indexID = url.lastPathComponent
      if !indexID.isEmpty, indexID != "/" {
        popToRoot()
        push(.indexDetail(indexID: indexID))
      }
    default:
      popToRoot()
    }
  }
}
