import MeridianDesignSystem
import MeridianModels
import MeridianServices
import SwiftUI

/// A log of recent reads, grouped by trading day. Each day shows the morning and afternoon picks and a mark
/// when the afternoon switched away from the morning pick.
public struct HistoryView: View {
  @Environment(RecommendationStore.self) private var store

  public init() {}

  /// Recent runs collapsed into per-day groups, newest day first.
  private var days: [DayGroup] {
    Self.groupByDay(store.history)
  }

  private static func groupByDay(_ history: [Recommendation]) -> [DayGroup] {
    let calendar = Calendar.current
    let grouped = Dictionary(grouping: history) { calendar.startOfDay(for: $0.date) }
    return grouped.keys.sorted(by: >).map { day in
      let runs = grouped[day] ?? []
      return DayGroup(
        day: day,
        morning: runs.first { $0.session == .morning },
        afternoon: runs.first { $0.session == .afternoon }
      )
    }
  }

  private var winnerScoreSeries: [Double] {
    store.history.reversed().compactMap { $0.winner?.attractiveness }
  }

  private var trendAccessibilityLabel: String {
    guard let last = winnerScoreSeries.last,
          let lo = winnerScoreSeries.min(),
          let hi = winnerScoreSeries.max()
    else { return "No trend data" }
    return "Winner score trend: latest \(Int((last * 100).rounded())), low \(Int((lo * 100).rounded())), high \(Int((hi * 100).rounded())), over \(winnerScoreSeries.count) readings"
  }

  private var trendOverviewCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Winner score trend", bundle: .module)
        .font(.system(.subheadline, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appInk.opacity(0.7))
      Sparkline(values: winnerScoreSeries)
        .frame(height: 44)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 14)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(trendAccessibilityLabel)
  }

  private var winnerDistribution: some View {
    let counts = Dictionary(grouping: store.history, by: \.winnerID)
      .mapValues(\.count)
      .sorted { $0.value > $1.value }
    let top3 = counts.prefix(3)
    return VStack(alignment: .leading, spacing: 8) {
      Text("Most picked", bundle: .module)
        .font(.system(.subheadline, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appInk.opacity(0.7))
      HStack(spacing: 14) {
        ForEach(Array(top3), id: \.key) { id, count in
          let info = FeatureSupport.display(for: id)
          VStack(spacing: 2) {
            Text(info.flag).font(.system(size: 20))
            Text("\(count)")
              .font(.appNumber(14, weight: .bold))
              .foregroundStyle(Color.appAccent)
          }
        }
        Spacer()
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 14)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "Most picked: " + Array(top3).map { id, count in
        "\(FeatureSupport.display(for: id).name) \(count) times"
      }.joined(separator: ", ")
    )
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SerifPageHeader(
          LocalizedStringKey(String(localized: "History", bundle: .module)),
          subtitle: LocalizedStringKey(
            String(localized: "How the pick has moved, day by day", bundle: .module)
          )
        )

        if days.isEmpty {
          Text("No history yet — your past reads will collect here.", bundle: .module)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        } else {
          if winnerScoreSeries.count > 2 {
            trendOverviewCard
          }
          if store.history.count >= 4 {
            winnerDistribution
          }
          ForEach(days) { group in
            dayCard(group)
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(Text("History", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
  }

  private func dayCard(_ group: DayGroup) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text(group.day.editorialDay)
          .font(.appHeadline)
          .foregroundStyle(Color.appInk)
        Spacer()
        if group.changed, let explanation = group.afternoon?.changeExplanation {
          VStack(alignment: .trailing, spacing: 2) {
            Label {
              Text("Changed", bundle: .module)
            } icon: {
              Image(systemName: "arrow.triangle.swap")
            }
            .font(.system(.caption, design: .rounded).weight(.semibold))
            .foregroundStyle(Color.appAccent)
            Text(
              "\(FeatureSupport.display(for: explanation.fromIndexID).shortName) → \(FeatureSupport.display(for: explanation.toIndexID).shortName)"
            )
            .font(.system(.caption2, design: .rounded))
            .foregroundStyle(.secondary)
          }
        }
      }

      if let morning = group.morning {
        runRow(morning)
      }
      if let afternoon = group.afternoon {
        if group.morning != nil {
          Divider().overlay(Color.appInk.opacity(0.06))
        }
        runRow(afternoon)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private func runRow(_ run: Recommendation) -> some View {
    let info = FeatureSupport.display(for: run.winnerID)
    return NavigationLink(value: RouterDestination.indexDetail(indexID: run.winnerID)) {
      HStack(spacing: 12) {
        Text(run.session.timeLabel)
          .font(.appNumber(14, weight: .semibold))
          .foregroundStyle(Color.appInk.opacity(0.55))
          .frame(minWidth: 48, alignment: .leading)
          .fixedSize()
        Text(info.flag).font(.system(size: 18))
        Text(info.name)
          .font(.system(.body, design: .serif))
          .foregroundStyle(Color.appInk)
        Spacer(minLength: 8)
        if let winner = run.winner {
          Text("\(Int((winner.attractiveness * 100).rounded()))")
            .font(.appNumber(15, weight: .semibold))
            .foregroundStyle(Color.appInk.opacity(0.7))
        }
      }
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(run.session.timeLabel), \(info.name), score \(run.winner.map { "\(Int(($0.attractiveness * 100).rounded()))" } ?? "")"
    )
    .accessibilityHint(Text("Opens index detail", bundle: .module))
  }
}

/// One day's pair of runs.
private struct DayGroup: Identifiable {
  let day: Date
  let morning: Recommendation?
  let afternoon: Recommendation?

  var id: Date {
    day
  }

  var changed: Bool {
    afternoon?.changeExplanation?.changed ?? false
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      NavigationStack {
        HistoryView()
      }
    }
  }
#endif
