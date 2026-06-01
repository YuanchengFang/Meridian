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
    // Ask to be reloaded in ~1 hour; the app pushes fresh payloads around the 10:00 / 14:30 runs and
    // WidgetKit coalesces requests, so a gentle cadence is enough.
    let refresh = Calendar.current.date(byAdding: .hour, value: 1, to: entry.date)
      ?? entry.date.addingTimeInterval(3600)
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
    .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
  }
}
