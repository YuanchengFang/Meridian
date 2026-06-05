import MeridianDesignSystem
import MeridianModels
import MeridianServices
import SwiftUI

/// A visual heat-map of all tracked indices, sorted by attractiveness. Each index is a tappable card
/// whose accent intensity reflects its score — hot (high attractiveness) to cool (low). Gives users
/// an instant sense of where value sits across the entire field at a glance.
private enum SortMode: String, CaseIterable {
  case score, region
}

public struct MarketOverviewView: View {
  @Environment(RecommendationStore.self) private var store
  @State private var selectedRegion: Region?
  @State private var sortMode: SortMode = .score

  public init() {}

  private var overviewSubtitle: String {
    if let today = store.today {
      return String(
        localized: "\(today.ranked.count) indices · \(today.date.editorialDay)",
        bundle: .module
      )
    }
    return String(localized: "All indices ranked by attractiveness", bundle: .module)
  }

  private var ranked: [IndexResult] {
    var all = store.today?.ranked ?? []
    if let region = selectedRegion {
      all = all.filter { MarketIndex.named($0.indexID)?.region == region }
    }
    if sortMode == .region {
      all.sort { lhs, rhs in
        let lr = MarketIndex.named(lhs.indexID)?.region.rawValue ?? ""
        let rr = MarketIndex.named(rhs.indexID)?.region.rawValue ?? ""
        if lr != rr { return lr < rr }
        return lhs.attractiveness > rhs.attractiveness
      }
    }
    return all
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SerifPageHeader(
          LocalizedStringKey(String(localized: "Market Overview", bundle: .module)),
          subtitle: LocalizedStringKey(overviewSubtitle)
        )

        if (store.today?.ranked ?? []).isEmpty {
          VStack(spacing: 12) {
            Image(systemName: "square.grid.2x2")
              .font(.system(size: 28, weight: .light))
              .foregroundStyle(Color.appTeal)
            Text("No scored data yet", bundle: .module)
              .font(.appHeadline)
              .foregroundStyle(Color.appInk)
            Button {
              Task { await store.refresh(session: nil, now: .now) }
            } label: {
              Text("Refresh now", bundle: .module)
            }
            .buttonStyle(.softPill)
            .fixedSize()
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 50)
        } else {
          regionFilter
          fieldSummary
          trendingSection
          heatGrid
            .animation(.easeInOut(duration: 0.3), value: sortMode)
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(Text("Overview", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      Menu {
        Picker(selection: $sortMode) {
          Text("By score", bundle: .module).tag(SortMode.score)
          Text("By region", bundle: .module).tag(SortMode.region)
        } label: {
          EmptyView()
        }
      } label: {
        Image(systemName: "arrow.up.arrow.down")
      }
      .buttonStyle(.circleIcon)
    }
    .refreshable {
      await store.refresh(session: nil, now: .now)
    }
  }

  // MARK: - Region filter

  private var regionFilter: some View {
    let allRanked = store.today?.ranked ?? []
    return ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 8) {
        filterChip(label: "All (\(allRanked.count))", region: nil)
        ForEach(Region.allCases, id: \.self) { region in
          let count = allRanked.count(where: { MarketIndex.named($0.indexID)?.region == region })
          if count > 0 {
            filterChip(label: "\(region.flag) \(count)", region: region)
          }
        }
      }
    }
  }

  private func filterChip(label: String, region: Region?) -> some View {
    let isSelected = selectedRegion == region
    return Button {
      withAnimation(.easeInOut(duration: 0.2)) {
        selectedRegion = region
      }
    } label: {
      Text(label)
        .font(.system(.footnote, design: .rounded).weight(.semibold))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
          Capsule(style: .continuous)
            .fill(isSelected ? Color.appAccent : Color.appChip)
        )
        .foregroundStyle(isSelected ? .white : Color.appInk)
    }
  }

  // MARK: - Field summary

  private var fieldSummary: some View {
    let scores = ranked.map(\.attractiveness)
    let avg = scores.reduce(0, +) / Double(max(scores.count, 1))
    let best = scores.max() ?? 0
    let worst = scores.min() ?? 0

    return HStack(spacing: 12) {
      summaryPill(
        label: Text("Best", bundle: .module),
        value: "\(Int((best * 100).rounded()))",
        color: .appPositive
      )
      summaryPill(
        label: Text("Avg", bundle: .module),
        value: "\(Int((avg * 100).rounded()))",
        color: .appTeal
      )
      summaryPill(
        label: Text("Worst", bundle: .module),
        value: "\(Int((worst * 100).rounded()))",
        color: .appCaution
      )
    }
    .frame(maxWidth: .infinity)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "Field summary: best \(Int((best * 100).rounded())), average \(Int((avg * 100).rounded())), worst \(Int((worst * 100).rounded()))"
    )
  }

  private func summaryPill(label: Text, value: String, color: Color) -> some View {
    VStack(spacing: 4) {
      Text(value)
        .font(.appNumber(22, weight: .bold))
        .foregroundStyle(color)
      label
        .font(.system(.caption, design: .rounded).weight(.medium))
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 12)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(color.opacity(0.08))
    )
  }

  // MARK: - Trending

  @ViewBuilder
  private var trendingSection: some View {
    let trending = FeatureSupport.trendingUp(in: store.history)
    if !trending.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("Trending up", bundle: .module)
          .font(.system(.subheadline, design: .rounded).weight(.semibold))
          .foregroundStyle(Color.appPositive)
        HStack(spacing: 12) {
          ForEach(trending, id: \.indexID) { item in
            let info = FeatureSupport.display(for: item.indexID)
            HStack(spacing: 4) {
              Text(info.flag)
              Text(info.shortName)
                .font(.system(.caption, design: .serif).weight(.medium))
                .lineLimit(1)
              Text("↑\(item.improvement)")
                .font(.system(.caption2, design: .rounded).weight(.bold))
                .foregroundStyle(Color.appPositive)
            }
          }
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(12)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(Color.appPositive.opacity(0.08))
      )
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        "Trending up: " + trending
          .map { "\(FeatureSupport.display(for: $0.indexID).name) up \($0.improvement)" }
          .joined(separator: ", ")
      )
    }
  }

  // MARK: - Heat grid

  private let columns = [
    GridItem(.flexible(), spacing: 12),
    GridItem(.flexible(), spacing: 12)
  ]

  private var heatGrid: some View {
    let winnerID = store.today?.winnerID ?? ""
    return LazyVGrid(columns: columns, spacing: 12) {
      ForEach(ranked) { result in
        NavigationLink(value: RouterDestination.indexDetail(indexID: result.indexID)) {
          heatCard(result)
        }
        .buttonStyle(.plain)
        .contextMenu {
          if result.indexID != winnerID, !winnerID.isEmpty {
            NavigationLink(value: RouterDestination.compare(leftID: winnerID, rightID: result.indexID)) {
              Label("Compare with #1", systemImage: "arrow.left.arrow.right")
            }
          }
          NavigationLink(value: RouterDestination.indexDetail(indexID: result.indexID)) {
            Label("View detail", systemImage: "chart.bar")
          }
        }
      }
    }
  }

  private func isRegionBest(_ result: IndexResult) -> Bool {
    guard let region = MarketIndex.named(result.indexID)?.region else { return false }
    let regionResults = (store.today?.ranked ?? []).filter { MarketIndex.named($0.indexID)?.region == region }
    return regionResults.first?.indexID == result.indexID
  }

  private func heatCard(_ result: IndexResult) -> some View {
    let info = FeatureSupport.display(for: result.indexID)
    let intensity = result.attractiveness
    let isWinner = result.rank == 1
    let regionBest = !isWinner && isRegionBest(result)
    let cardColor = Color.appAccent.opacity(0.08 + intensity * 0.22)

    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 6) {
        Text(info.flag)
          .font(.system(size: 18))
        Spacer()
        Text("\(Int((result.attractiveness * 100).rounded()))")
          .font(.appNumber(18, weight: .bold))
          .foregroundStyle(Color.appInk)
      }
      Text(info.shortName)
        .font(.system(.footnote, design: .serif).weight(.medium))
        .foregroundStyle(Color.appInk.opacity(0.8))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
      HStack(spacing: 6) {
        Text("#\(result.rank)")
          .font(.system(.caption2, design: .rounded).weight(.semibold))
          .foregroundStyle(Color.appInk.opacity(0.5))
        if regionBest {
          Text("Region best", bundle: .module)
            .font(.system(.caption2, design: .rounded).weight(.medium))
            .foregroundStyle(Color.appTeal)
        } else if result.strongFactorCount >= 4 {
          Text("●●●●")
            .font(.system(size: 5))
            .foregroundStyle(Color.appPositive.opacity(0.6))
        }
      }
    }
    .padding(12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(cardColor)
    )
    .overlay(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .strokeBorder(
          isWinner ? Color.appAccent.opacity(0.4) : Color.appInk.opacity(0.06),
          lineWidth: isWinner ? 2 : 1
        )
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(info.name), rank \(result.rank), score \(Int((result.attractiveness * 100).rounded()))"
    )
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      NavigationStack {
        MarketOverviewView()
      }
    }
  }
#endif
