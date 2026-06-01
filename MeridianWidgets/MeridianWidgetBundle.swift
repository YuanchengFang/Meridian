import SwiftUI
import WidgetKit

/// The widget bundle entry point. Meridian ships a single timeline widget today; the bundle leaves room
/// to add more (e.g. a ranking widget) later.
@main
struct MeridianWidgetBundle: WidgetBundle {
  var body: some Widget {
    MeridianWidget()
  }
}
