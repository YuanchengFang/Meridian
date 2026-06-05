import MeridianDesignSystem
import MeridianModels
import MeridianServices
import SwiftUI

/// A single index in detail: its recent attractiveness path, the full factor breakdown (each factor's bar
/// carries the raw CAPE / PE / yield / ERP figures in its self-documenting detail line), and the data
/// provenance behind the read. Works purely from the scored `IndexResult` in the store — no extra fetch.
public struct IndexDetailView: View {
  @Environment(RecommendationStore.self) private var store
  let indexID: String

  public init(indexID: String) {
    self.indexID = indexID
  }

  private var index: MarketIndex? {
    MarketIndex.named(indexID)
  }

  /// The latest scored result for this index from the current run.
  private var result: IndexResult? {
    store.today?.ranked.first { $0.indexID == indexID }
  }

  /// The raw snapshot behind the current run, when available, for price history and the fundamental inputs.
  private var snapshot: IndexSnapshot? {
    store.latestSnapshots[indexID]
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header

        if let result {
          summaryCard(result)
          radarSection(result)
          trendCard
          if let snapshot { inputsCard(snapshot) }
          factorCard(result)
          similarIndicesSection(result)
          if let snapshot {
            HStack(spacing: 4) {
              Text("Data as of:", bundle: .module)
              Text(snapshot.asOf, style: .relative)
              Text("ago", bundle: .module)
            }
            .font(.footnote)
            .foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity)
            .padding(.top, 4)
          }
        } else if store.isRefreshing {
          VStack(spacing: 14) {
            ProgressView()
            Text("Loading data…", bundle: .module)
              .font(.callout)
              .foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity)
          .padding(.vertical, 60)
        } else {
          Text("No scored data for this index yet.", bundle: .module)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 60)
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(index?.shortName ?? indexID.uppercased())
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .topBarTrailing) {
        if let result {
          if let winnerID = store.today?.winnerID, winnerID != indexID {
            NavigationLink(value: RouterDestination.compare(leftID: winnerID, rightID: indexID)) {
              Image(systemName: "arrow.left.arrow.right")
            }
            .buttonStyle(.circleIcon)
            .accessibilityLabel(Text("Compare with winner", bundle: .module))
          }
          ShareLink(item: shareText(result)) {
            Image(systemName: "square.and.arrow.up")
          }
          .buttonStyle(.circleIcon)
        }
      }
    }
  }

  private func shareText(_ result: IndexResult) -> String {
    let info = FeatureSupport.display(for: result.indexID)
    let score = Int((result.attractiveness * 100).rounded())
    return "\(info.name) — Buy Attractiveness \(score)/100 (Rank #\(result.rank)) via Meridian"
  }

  // MARK: - Sections

  private var header: some View {
    let info = FeatureSupport.display(for: indexID)
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 10) {
        Text(info.flag).font(.system(size: 30))
        Text(info.name)
          .font(.appLargeTitle)
          .foregroundStyle(Color.appInk)
          .fixedSize(horizontal: false, vertical: true)
      }
      if let index {
        HStack(spacing: 8) {
          Text("\(index.symbol) · \(index.region.displayName) · \(index.currency)")
            .font(.callout)
            .foregroundStyle(.secondary)
          if let snap = snapshot {
            Text(FeatureSupport.price(snap.price))
              .font(.appNumber(14, weight: .semibold))
              .foregroundStyle(Color.appInk.opacity(0.7))
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.top, 4)
  }

  private var previousRank: Int? {
    guard store.history.count > 1 else { return nil }
    return store.history.dropFirst().first?.ranked.first { $0.indexID == indexID }?.rank
  }

  private func similarIndicesSection(_ result: IndexResult) -> some View {
    let nearby = (store.today?.ranked ?? [])
      .filter { $0.indexID != result.indexID }
      .sorted {
        abs($0.attractiveness - result.attractiveness) < abs($1.attractiveness - result.attractiveness)
      }
      .prefix(3)

    return Group {
      if !nearby.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          Text("Similar scores", bundle: .module)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(Color.appInk.opacity(0.7))
          ForEach(Array(nearby)) { neighbor in
            let info = FeatureSupport.display(for: neighbor.indexID)
            NavigationLink(value: RouterDestination.compare(leftID: indexID, rightID: neighbor.indexID)) {
              HStack(spacing: 8) {
                Text(info.flag).font(.system(size: 16))
                Text(info.shortName)
                  .font(.system(.subheadline, design: .serif))
                  .foregroundStyle(Color.appInk)
                Spacer()
                Text("\(Int((neighbor.attractiveness * 100).rounded()))")
                  .font(.appNumber(14, weight: .semibold))
                  .foregroundStyle(Color.appInk.opacity(0.6))
                Image(systemName: "arrow.left.arrow.right")
                  .font(.system(size: 10))
                  .foregroundStyle(Color.appTeal)
              }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(info.name), score \(Int((neighbor.attractiveness * 100).rounded()))")
            .accessibilityHint(Text("Compare side by side", bundle: .module))
          }
        }
        .softCard(padding: 14)
      }
    }
  }

  private func radarSection(_ result: IndexResult) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Factor profile", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      FactorRadar(factors: result.factors)
        .frame(maxWidth: .infinity)
    }
    .softCard(padding: 18)
  }

  private var fieldAverage: Double? {
    guard let ranked = store.today?.ranked, !ranked.isEmpty else { return nil }
    return ranked.reduce(0.0) { $0 + $1.attractiveness } / Double(ranked.count)
  }

  private func summaryCard(_ result: IndexResult) -> some View {
    HStack(alignment: .center, spacing: 16) {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          Text("Rank #\(result.rank)", bundle: .module)
            .font(.appHeadline)
            .foregroundStyle(Color.appInk)
          if let prev = previousRank, prev != result.rank {
            let delta = prev - result.rank
            Text(delta > 0 ? "↑\(delta)" : "↓\(abs(delta))")
              .font(.system(.caption, design: .rounded).weight(.bold))
              .foregroundStyle(delta > 0 ? Color.appPositive : Color.appCaution)
          }
        }
        if let avg = fieldAverage {
          let diff = result.attractiveness - avg
          Text(
            diff >= 0
              ? "+\(FeatureSupport.marginPoints(diff)) vs avg"
              : "\(FeatureSupport.marginPoints(diff)) vs avg"
          )
          .font(.system(.caption, design: .rounded).weight(.medium))
          .foregroundStyle(diff >= 0 ? Color.appPositive : Color.appCaution)
        }
        ProvenanceChip(provenance: result.provenance)
      }
      Spacer(minLength: 8)
      AttractivenessGauge(score: result.attractiveness, diameter: 84)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  /// Prefer the real recent price path; fall back to attractiveness across recent runs when no snapshot
  /// history is available.
  @ViewBuilder
  private var trendCard: some View {
    let priceSeries = snapshot?.closeHistory ?? []
    let attractivenessSeries = store.history.reversed().compactMap { run in
      run.ranked.first { $0.indexID == indexID }?.attractiveness
    }
    if priceSeries.count > 1 {
      sparklineCard(title: Text("Price · recent sessions", bundle: .module), values: priceSeries)
    } else if attractivenessSeries.count > 1 {
      sparklineCard(
        title: Text("Attractiveness over recent runs", bundle: .module),
        values: attractivenessSeries
      )
    }
  }

  private func sparklineCard(title: Text, values: [Double]) -> some View {
    let trend = Self.trendDescription(values)
    return VStack(alignment: .leading, spacing: 10) {
      title
        .font(.system(.subheadline, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appInk.opacity(0.7))
      Sparkline(values: values)
        .frame(height: 56)
      if values.count > 20 {
        timeAxis(count: values.count)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Chart: \(trend)")
  }

  private static func trendDescription(_ values: [Double]) -> String {
    guard let first = values.first, let last = values.last, first > 0 else {
      return "No data"
    }
    let change = (last - first) / first * 100
    let direction = change >= 0 ? "up" : "down"
    return "\(values.count) sessions, \(direction) \(String(format: "%.0f", abs(change)))%"
  }

  private func timeAxis(count: Int) -> some View {
    let calendar = Calendar.current
    let today = Date.now
    // ~220 trading days ≈ 1 calendar year. Approximate trading days → calendar days ratio.
    let calendarDays = Double(count) / 220.0 * 305.0
    let startDate = calendar.date(byAdding: .day, value: -Int(calendarDays), to: today) ?? today

    let labels = Self.monthLabels(from: startDate, to: today, slots: 4)
    return HStack {
      ForEach(Array(labels.enumerated()), id: \.offset) { _, label in
        Text(label)
          .font(.system(.caption2, design: .rounded))
          .foregroundStyle(Color.appInk.opacity(0.3))
        if label != labels.last {
          Spacer()
        }
      }
    }
  }

  private static let monthDayFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("MMMd")
    return f
  }()

  private static let monthFormatter: DateFormatter = {
    let f = DateFormatter()
    f.setLocalizedDateFormatFromTemplate("MMM")
    return f
  }()

  private static func monthLabels(from start: Date, to end: Date, slots: Int) -> [String] {
    let totalInterval = end.timeIntervalSince(start)
    guard totalInterval > 0, slots >= 2 else { return [] }
    var labels: [String] = []
    for i in 0 ..< slots {
      let fraction = Double(i) / Double(slots - 1)
      let date = start.addingTimeInterval(totalInterval * fraction)
      let formatter = (i == 0 || i == slots - 1) ? monthDayFormatter : monthFormatter
      labels.append(formatter.string(from: date))
    }
    return labels
  }

  /// The raw fundamental inputs behind the score, straight from the snapshot.
  private func inputsCard(_ snapshot: IndexSnapshot) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Inputs", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      inputRow(Text("Price", bundle: .module), FeatureSupport.price(snapshot.price))
      if let cape = snapshot.cape { inputRow(Text(verbatim: "CAPE"), String(format: "%.1f", cape)) }
      if let pe = snapshot.trailingPE {
        inputRow(Text("Trailing P/E", bundle: .module), String(format: "%.1f", pe))
      }
      if let div = snapshot.dividendYield {
        inputRow(Text("Dividend yield", bundle: .module), FeatureSupport.percent(div))
      }
      if let ten = snapshot.tenYearYield {
        inputRow(Text("Local 10-year", bundle: .module), FeatureSupport.percent(ten))
      }
      if let erp = snapshot.earningsYield, let ten = snapshot.tenYearYield {
        inputRow(Text("Risk premium", bundle: .module), FeatureSupport.percent(erp - ten))
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private func inputRow(_ label: Text, _ value: String) -> some View {
    HStack {
      label
        .font(.subheadline)
        .foregroundStyle(Color.appInk.opacity(0.75))
      Spacer(minLength: 8)
      Text(value)
        .font(.appNumber(15, weight: .semibold))
        .foregroundStyle(Color.appInk)
    }
  }

  private var morningResult: IndexResult? {
    store.morning?.ranked.first { $0.indexID == indexID }
  }

  private func factorCard(_ result: IndexResult) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Factor breakdown", bundle: .module)
          .font(.appHeadline)
          .foregroundStyle(Color.appInk)
        Spacer()
        Text("\(Int((result.attractiveness * 100).rounded()))/100")
          .font(.appNumber(15, weight: .semibold))
          .foregroundStyle(Color.appAccent)
      }
      ForEach(result.factors) { factor in
        VStack(alignment: .leading, spacing: 4) {
          FactorBar(factor)
          if let prev = morningResult?.factor(factor.kind) {
            let delta = factor.value - prev.value
            if abs(delta) > 0.001 {
              HStack(spacing: 4) {
                Image(systemName: delta > 0 ? "arrow.up.right" : "arrow.down.right")
                  .font(.system(size: 9, weight: .bold))
                Text(
                  "\(delta > 0 ? "+" : "")\(Int((delta * 100).rounded())) since morning",
                  bundle: .module
                )
              }
              .font(.system(.caption2, design: .rounded).weight(.medium))
              .foregroundStyle(delta > 0 ? Color.appPositive : Color.appCaution)
              .padding(.leading, 26)
            }
          }
        }
      }
      if let weakest = result.weakestFactor, weakest.value < 0.3 {
        HStack(spacing: 6) {
          Image(systemName: "exclamationmark.circle")
            .font(.system(size: 11))
            .foregroundStyle(Color.appCaution)
          Text(
            "Held back by \(weakest.kind.title.lowercased()) (\(Int((weakest.value * 100).rounded()))/100)",
            bundle: .module
          )
          .font(.system(.caption, design: .rounded))
          .foregroundStyle(Color.appCaution)
        }
        .padding(.top, 4)
      }
      Text(
        "Each factor's figures — CAPE, PE, yields and the equity risk premium — are shown in its detail line above.",
        bundle: .module
      )
      .font(.footnote)
      .foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }
}

/// A small capsule describing where a read's numbers came from.
private struct ProvenanceChip: View {
  let provenance: DataProvenance

  private var label: String {
    switch provenance {
    case .live: String(localized: "Live data", bundle: .module)
    case .cached: String(localized: "Cached data", bundle: .module)
    case .seed: String(localized: "Bundled data", bundle: .module)
    }
  }

  private var systemImage: String {
    switch provenance {
    case .live: "dot.radiowaves.left.and.right"
    case .cached: "externaldrive"
    case .seed: "shippingbox"
    }
  }

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: systemImage)
      Text(label)
    }
    .font(.system(.footnote, design: .rounded).weight(.medium))
    .foregroundStyle(provenance.isFresh ? Color.appPositive : Color.appInk.opacity(0.6))
    .padding(.horizontal, 12)
    .padding(.vertical, 7)
    .background(
      Capsule(style: .continuous)
        .fill((provenance.isFresh ? Color.appPositive : Color.appInk).opacity(0.12))
    )
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      NavigationStack {
        IndexDetailView(indexID: "spx")
      }
    }
  }
#endif
