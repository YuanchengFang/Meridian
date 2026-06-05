import MeridianDesignSystem
import MeridianModels
import SwiftUI
import WidgetKit

/// Routes the shared payload to the right layout for the requested widget family. All layouts use the
/// `MeridianDesignSystem` tokens so the widget reads as a natural extension of the app. The layouts are
/// deliberately spare — flag, index name, and the attractiveness gauge — so the widget stays glanceable
/// and never crowds the home screen with prose.
struct MeridianWidgetView: View {
  @Environment(\.widgetFamily) private var family
  let snapshot: WidgetSnapshot

  var body: some View {
    switch family {
    case .accessoryInline:
      AccessoryInlineWidget(snapshot: snapshot)
    case .accessoryCircular:
      AccessoryCircularWidget(snapshot: snapshot)
        .containerBackground(.clear, for: .widget)
    case .accessoryRectangular:
      AccessoryRectangularWidget(snapshot: snapshot)
        .containerBackground(.clear, for: .widget)
    case .systemMedium:
      MediumWidget(snapshot: snapshot)
        .containerBackground(Color.appBackground, for: .widget)
        .widgetURL(URL(string: "meridian://today"))
    default:
      SmallWidget(snapshot: snapshot)
        .containerBackground(Color.appBackground, for: .widget)
        .widgetURL(URL(string: "meridian://today"))
    }
  }
}

// MARK: - Shared pieces

/// A subtle "changed this afternoon" mark — a small arrow in the warm accent. Purely a glyph, no text.
private struct ChangedMark: View {
  var body: some View {
    Image(systemName: "arrow.triangle.swap")
      .font(.system(size: 11, weight: .bold))
      .foregroundStyle(Color.appAccent)
      .accessibilityLabel(Text("Pick changed this afternoon"))
  }
}

/// Shows a faint timestamp when data is stale (>4 hours old).
private struct StalenessLabel: View {
  let asOf: Date

  private var isStale: Bool {
    Date.now.timeIntervalSince(asOf) > 4 * 3600
  }

  var body: some View {
    if isStale {
      Text(asOf, style: .relative)
        .font(.system(.caption2, design: .rounded))
        .foregroundStyle(.secondary)
        .lineLimit(1)
    }
  }
}

/// Flag + short name header, shared by the system families.
private struct PickHeader: View {
  let snapshot: WidgetSnapshot
  var nameFont: Font = .serifTitle(17, weight: .semibold)

  var body: some View {
    HStack(spacing: 6) {
      Text(snapshot.regionFlag)
        .font(.system(size: 15))
      Text(snapshot.winnerShortName)
        .font(nameFont)
        .foregroundStyle(Color.appInk)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      Spacer(minLength: 0)
      if snapshot.changedFromMorning { ChangedMark() }
    }
  }
}

// MARK: - Small (home screen)

private struct SmallWidget: View {
  let snapshot: WidgetSnapshot

  var body: some View {
    VStack(spacing: 0) {
      PickHeader(snapshot: snapshot)
      Spacer(minLength: 6)
      AttractivenessGauge(score: snapshot.attractiveness, diameter: 78, lineWidth: 8)
      Spacer(minLength: 2)
      StalenessLabel(asOf: snapshot.asOf)
    }
  }
}

// MARK: - Medium (home screen)

private struct MediumWidget: View {
  let snapshot: WidgetSnapshot

  var body: some View {
    HStack(spacing: 16) {
      AttractivenessGauge(score: snapshot.attractiveness, diameter: 96, lineWidth: 9)

      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 8) {
          Text(snapshot.regionFlag)
            .font(.system(size: 20))
          Text(snapshot.winnerShortName)
            .font(.serifTitle(22, weight: .semibold))
            .foregroundStyle(Color.appInk)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          if snapshot.changedFromMorning { ChangedMark() }
        }
        Text(snapshot.headline)
          .font(.system(.footnote, design: .serif))
          .foregroundStyle(Color.appInk.opacity(0.75))
          .lineLimit(2)
        HStack(spacing: 6) {
          ConvictionBadge(snapshot.conviction)
          StalenessLabel(asOf: snapshot.asOf)
        }
      }
      Spacer(minLength: 0)
    }
  }
}

// MARK: - Accessory rectangular (lock screen)

private struct AccessoryRectangularWidget: View {
  let snapshot: WidgetSnapshot

  var body: some View {
    HStack(spacing: 6) {
      Text(snapshot.winnerShortName)
        .font(.headline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      if snapshot.changedFromMorning {
        Image(systemName: "arrow.triangle.swap")
          .font(.system(size: 11, weight: .bold))
      }
      Spacer(minLength: 0)
      Text("\(Int((snapshot.attractiveness * 100).rounded()))")
        .font(.system(.title3, design: .rounded).weight(.semibold))
    }
  }
}

// MARK: - Accessory inline (lock screen single line)

private struct AccessoryInlineWidget: View {
  let snapshot: WidgetSnapshot

  var body: some View {
    Text("\(snapshot.winnerShortName) \(Int((snapshot.attractiveness * 100).rounded()))")
  }
}

// MARK: - Accessory circular (lock screen gauge)

private struct AccessoryCircularWidget: View {
  let snapshot: WidgetSnapshot

  var body: some View {
    Gauge(value: snapshot.attractiveness) {
      Text(snapshot.regionFlag)
    } currentValueLabel: {
      Text("\(Int((snapshot.attractiveness * 100).rounded()))")
        .font(.system(.body, design: .rounded).weight(.semibold))
    }
    .gaugeStyle(.accessoryCircular)
  }
}
