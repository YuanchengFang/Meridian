import MeridianDesignSystem
import MeridianModels
import SwiftUI
import WidgetKit

/// One timeline entry: the moment it represents plus the denormalized pick payload to render.
struct MeridianEntry: TimelineEntry {
  let date: Date
  let snapshot: WidgetSnapshot
}

/// Reads the shared App Group payload and hands WidgetKit a single entry. The payload is refreshed by the
/// app (foreground + background run), so the widget only needs to ask to be reloaded periodically; it
/// never does any scoring itself.
struct MeridianProvider: TimelineProvider {
  func placeholder(in context: Context) -> MeridianEntry {
    MeridianEntry(date: .now, snapshot: .placeholder)
  }

  func getSnapshot(in context: Context, completion: @escaping (MeridianEntry) -> Void) {
    completion(currentEntry())
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<MeridianEntry>) -> Void) {
    let entry = currentEntry()
    // Reload more frequently during market hours (every 30 min), less frequently outside (2 hours).
    // The app pushes WidgetCenter.reloadAllTimelines() on each run, so this is just a fallback.
    let calendar = Calendar.current
    let hour = calendar.component(.hour, from: entry.date)
    let isMarketHours = (9 ... 15).contains(hour)
    let refreshInterval: TimeInterval = isMarketHours ? 1800 : 7200
    let refresh = entry.date.addingTimeInterval(refreshInterval)
    completion(Timeline(entries: [entry], policy: .after(refresh)))
  }

  private func currentEntry() -> MeridianEntry {
    MeridianEntry(date: .now, snapshot: WidgetSnapshotReader.read() ?? .placeholder)
  }
}

/// Meridian's home- and lock-screen widget: a calm, glanceable card for today's most attractive index.
struct MeridianWidget: Widget {
  static let kind = "MeridianWidget"

  var body: some WidgetConfiguration {
    StaticConfiguration(kind: Self.kind, provider: MeridianProvider()) { entry in
      MeridianWidgetView(snapshot: entry.snapshot)
    }
    .configurationDisplayName(Text("Today's Pick"))
    .description(Text("Meridian's most attractive index to buy now, with its score and headline."))
    .supportedFamilies([
      .systemSmall,
      .systemMedium,
      .accessoryRectangular,
      .accessoryInline,
      .accessoryCircular
    ])
  }
}
