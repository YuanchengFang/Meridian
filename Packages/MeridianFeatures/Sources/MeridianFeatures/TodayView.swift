import MeridianDesignSystem
import MeridianModels
import MeridianServices
import SwiftUI

/// The home screen: today's pick rendered as a hero (name, flag, gauge, conviction, one-line rationale),
/// the factor breakdown, an optional "why it changed this afternoon" card, and the ranked field. Reads the
/// shared `RecommendationStore` from the environment — no view model. Pull-to-refresh re-runs the engine.
public struct TodayView: View {
  @Environment(RecommendationStore.self) private var store
  @Environment(Router.self) private var router
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showFullRanking = false

  public init() {}

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SerifPageHeader(
          LocalizedStringKey(String(localized: "Today", bundle: .module)),
          subtitle: LocalizedStringKey(subtitle)
        )

        if let error = store.lastError {
          errorBanner(error)
            .transition(.asymmetric(
              insertion: .move(edge: .top).combined(with: .opacity),
              removal: .opacity
            ))
        }

        if let today = store.today, let winner = today.winner {
          NavigationLink(value: RouterDestination.indexDetail(indexID: winner.indexID)) {
            heroCard(today: today, winner: winner)
          }
          .buttonStyle(.plain)
          .transition(.opacity.combined(with: .move(edge: .bottom)))
          if let insight = FeatureSupport.fieldInsight(for: today) {
            insightBanner(insight)
          }
          factorCard(winner: winner)
          if let change = today.changeExplanation, change.changed {
            changeCard(change)
          }
          fieldScoreRow(today: today)
          rankingCard(today: today)
          dataFooter(today: today)
        } else if store.isRefreshing {
          loadingState
        } else {
          emptyState
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .animation(reduceMotion ? nil : .easeInOut(duration: 0.3), value: store.today?.id)
    .appScreenBackground()
    .navigationTitle("")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar { toolbarButtons }
    .refreshable {
      await store.refresh(session: nil, now: .now)
      if store.lastError == nil {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
      }
    }
  }

  // MARK: - Header

  private var subtitle: String {
    if let today = store.today {
      return FeatureSupport.marketMoodGreeting(for: today, now: .now)
    }
    return String(localized: "Your twice-daily read on where value sits", bundle: .module)
  }

  @ToolbarContentBuilder
  private var toolbarButtons: some ToolbarContent {
    ToolbarItemGroup(placement: .topBarTrailing) {
      if let today = store.today {
        ShareLink(item: FeatureSupport.dailySummary(for: today)) {
          Image(systemName: "square.and.arrow.up")
        }
        .buttonStyle(.circleIcon)
        .accessibilityLabel(Text("Share", bundle: .module))
      }
      NavigationLink(value: RouterDestination.marketOverview) {
        Image(systemName: "square.grid.2x2")
      }
      .buttonStyle(.circleIcon)
      .accessibilityLabel(Text("Market Overview", bundle: .module))
      NavigationLink(value: RouterDestination.history) {
        Image(systemName: "clock.arrow.circlepath")
      }
      .buttonStyle(.circleIcon)
      .accessibilityLabel(Text("History", bundle: .module))
      NavigationLink(value: RouterDestination.methodology) {
        Image(systemName: "book")
      }
      .buttonStyle(.circleIcon)
      .accessibilityLabel(Text("Methodology", bundle: .module))
      NavigationLink(value: RouterDestination.settings) {
        Image(systemName: "gearshape")
      }
      .buttonStyle(.circleIcon)
      .accessibilityLabel(Text("Settings", bundle: .module))
    }
  }

  // MARK: - Hero

  private func heroCard(today: Recommendation, winner: IndexResult) -> some View {
    let info = FeatureSupport.display(for: winner.indexID)
    return VStack(alignment: .leading, spacing: 16) {
      Text("Today's pick", bundle: .module)
        .font(.system(.footnote, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appTeal)
        .textCase(.uppercase)

      HStack(alignment: .center, spacing: 12) {
        VStack(alignment: .leading, spacing: 8) {
          HStack(spacing: 8) {
            Text(info.flag).font(.system(size: 26))
            Text(info.name)
              .font(.appTitle)
              .foregroundStyle(Color.appInk)
              .lineLimit(2)
              .minimumScaleFactor(0.8)
          }
          HStack(spacing: 8) {
            ConvictionBadge(FeatureSupport.conviction(for: today))
            let streak = FeatureSupport.winnerStreak(history: store.history, currentWinnerID: today.winnerID)
            if streak > 1 {
              Text("\(streak)× pick", bundle: .module)
                .font(.system(.caption2, design: .rounded).weight(.semibold))
                .foregroundStyle(Color.appInk.opacity(0.5))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.appInk.opacity(0.06)))
            }
          }
        }
        Spacer(minLength: 4)
        AttractivenessGauge(score: winner.attractiveness, diameter: 84)
      }

      Text(FeatureSupport.rationale(for: winner))
        .font(.system(.body, design: .serif))
        .foregroundStyle(Color.appInk.opacity(0.85))
        .fixedSize(horizontal: false, vertical: true)

      if today.winnerMargin > 0, let runnerUp = today.ranked.dropFirst().first {
        let runnerInfo = FeatureSupport.display(for: runnerUp.indexID)
        HStack(spacing: 6) {
          Image(systemName: "arrow.up.right")
            .font(.system(size: 11, weight: .bold))
          Text(
            "\(FeatureSupport.marginPoints(today.winnerMargin)) pts ahead of \(runnerInfo.shortName)",
            bundle: .module
          )
        }
        .font(.system(.caption, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appPositive)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  // MARK: - Factor breakdown

  private func factorCard(winner: IndexResult) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        sectionTitle(Text("Why", bundle: .module), systemImage: "list.bullet.rectangle")
        Spacer()
        Text(
          "\(winner.strongFactorCount)/\(winner.factors.count) strong",
          bundle: .module
        )
        .font(.system(.caption, design: .rounded).weight(.medium))
        .foregroundStyle(Color.appInk.opacity(0.4))
      }
      ForEach(winner.factors) { factor in
        FactorBar(factor)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  // MARK: - Change explanation

  private func changeCard(_ change: ChangeExplanation) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      sectionTitle(
        Text("Why it changed this afternoon", bundle: .module),
        systemImage: "arrow.triangle.swap"
      )

      Text(change.summary)
        .font(.system(.body, design: .serif))
        .foregroundStyle(Color.appInk.opacity(0.85))
        .fixedSize(horizontal: false, vertical: true)

      if !change.drivers.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          Text("Leading drivers", bundle: .module)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(Color.appInk.opacity(0.7))
          ForEach(change.drivers.prefix(3)) { driver in
            DriverRow(delta: driver)
          }
        }
      }

      if !change.risks.isEmpty {
        Divider().overlay(Color.appInk.opacity(0.08))
        VStack(alignment: .leading, spacing: 14) {
          Text("Risks to weigh", bundle: .module)
            .font(.system(.subheadline, design: .rounded).weight(.semibold))
            .foregroundStyle(Color.appInk.opacity(0.7))
          ForEach(change.risks) { risk in
            RiskCallout(risk)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  // MARK: - Ranking

  private func rankingCard(today: Recommendation) -> some View {
    let visible = showFullRanking ? today.ranked : Array(today.ranked.prefix(3))
    return VStack(alignment: .leading, spacing: 8) {
      HStack {
        sectionTitle(Text("Full ranking", bundle: .module), systemImage: "trophy")
        Spacer()
        if today.ranked.count > 3 {
          Button {
            withAnimation(.easeInOut(duration: 0.2)) { showFullRanking.toggle() }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
          } label: {
            Text(showFullRanking ? "Show less" : "View full ranking", bundle: .module)
              .padding(.vertical, 8)
              .padding(.horizontal, 4)
          }
          .font(.system(.footnote, design: .rounded).weight(.semibold))
          .foregroundStyle(Color.appTeal)
        }
      }
      .padding(.bottom, 4)

      ForEach(Array(visible.enumerated()), id: \.element.id) { _, result in
        NavigationLink(value: RouterDestination.indexDetail(indexID: result.indexID)) {
          let info = FeatureSupport.display(for: result.indexID)
          IndexRow(
            rank: result.rank,
            name: info.name,
            regionFlag: info.flag,
            attractiveness: result.attractiveness,
            isWinner: result.indexID == today.winnerID
          )
        }
        .buttonStyle(.plain)
        .contextMenu {
          if result.indexID != today.winnerID {
            NavigationLink(value: RouterDestination.compare(
              leftID: today.winnerID,
              rightID: result.indexID
            )) {
              Label("Compare with #1", systemImage: "arrow.left.arrow.right")
            }
          }
        }
        if result.id != visible.last?.id {
          Divider().overlay(Color.appInk.opacity(0.06))
        }
      }
      if store.history.count <= 1 {
        NavigationLink(value: RouterDestination.methodology) {
          HStack(spacing: 6) {
            Image(systemName: "book")
              .font(.system(size: 12))
            Text("Learn how this works", bundle: .module)
              .font(.system(.footnote, design: .rounded).weight(.semibold))
          }
          .foregroundStyle(Color.appTeal)
          .frame(maxWidth: .infinity)
          .padding(.top, 6)
        }
        .buttonStyle(.plain)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  // MARK: - States

  private var loadingState: some View {
    VStack(spacing: 16) {
      RoundedRectangle(cornerRadius: 22, style: .continuous)
        .fill(Color.appCard)
        .frame(height: 200)
        .overlay(ProgressView())
      RoundedRectangle(cornerRadius: 22, style: .continuous)
        .fill(Color.appCard)
        .frame(height: 120)
      RoundedRectangle(cornerRadius: 22, style: .continuous)
        .fill(Color.appCard)
        .frame(height: 80)
    }
    .redacted(reason: .placeholder)
  }

  private var emptyState: some View {
    VStack(spacing: 14) {
      Image(systemName: "chart.bar.doc.horizontal")
        .font(.system(size: 32, weight: .light))
        .foregroundStyle(Color.appTeal)
      Text("No read yet", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      Text("Pull to refresh to compute today's recommendation.", bundle: .module)
        .font(.callout)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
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
  }

  private func errorBanner(_ message: String) -> some View {
    HStack(alignment: .top, spacing: 10) {
      Image(systemName: "wifi.slash")
        .foregroundStyle(Color.appCaution)
      VStack(alignment: .leading, spacing: 4) {
        Text(message)
          .font(.footnote)
          .foregroundStyle(Color.appInk.opacity(0.8))
          .fixedSize(horizontal: false, vertical: true)
        Button {
          Task { await store.refresh(session: nil, now: .now) }
        } label: {
          Text("Retry", bundle: .module)
            .font(.system(.footnote, design: .rounded).weight(.semibold))
        }
        .foregroundStyle(Color.appTeal)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .fill(Color.appWarmTag.opacity(0.35))
    )
  }

  private func fieldScoreRow(today: Recommendation) -> some View {
    let avg = today.ranked.reduce(0.0) { $0 + $1.attractiveness } / max(Double(today.ranked.count), 1)
    let avgInt = Int((avg * 100).rounded())
    return HStack(spacing: 10) {
      Image(systemName: "chart.bar.fill")
        .font(.system(size: 13))
        .foregroundStyle(Color.appTeal)
      Text("Field average: \(avgInt)/100", bundle: .module)
        .font(.system(.footnote, design: .rounded).weight(.medium))
        .foregroundStyle(Color.appInk.opacity(0.7))
      Spacer()
      NavigationLink(value: RouterDestination.marketOverview) {
        Text("See all →", bundle: .module)
          .font(.system(.footnote, design: .rounded).weight(.semibold))
          .foregroundStyle(Color.appTeal)
      }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(Color.appChip.opacity(0.6))
    )
  }

  private func insightBanner(_ text: String) -> some View {
    HStack(spacing: 8) {
      Image(systemName: "lightbulb.fill")
        .font(.system(size: 12))
        .foregroundStyle(Color.appAccent)
      Text(text)
        .font(.system(.footnote, design: .serif))
        .foregroundStyle(Color.appInk.opacity(0.8))
        .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(12)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Color.appAccent.opacity(0.08))
    )
  }

  private func sectionTitle(_ text: Text, systemImage: String) -> some View {
    HStack(spacing: 8) {
      Image(systemName: systemImage)
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.appTeal)
      text
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }

  private func dataFooter(today: Recommendation) -> some View {
    VStack(spacing: 4) {
      HStack(spacing: 8) {
        HStack(spacing: 4) {
          Image(systemName: "clock")
            .font(.system(size: 11))
          Text(today.generatedAt, style: .relative)
          Text("ago", bundle: .module)
        }
        Text("·")
        Text(MarketHours.statusLabel())
      }
      if let nextLabel = nextReadLabel(after: today) {
        Text(nextLabel)
          .foregroundStyle(.quaternary)
      }
    }
    .font(.footnote)
    .foregroundStyle(.tertiary)
    .frame(maxWidth: .infinity, alignment: .center)
    .padding(.top, 8)
  }

  private func nextReadLabel(after today: Recommendation) -> String? {
    let now = Date.now
    let cal = Calendar.current
    let hour = cal.component(.hour, from: now)
    let minute = cal.component(.minute, from: now)
    let currentMinutes = hour * 60 + minute
    let morningMinutes = RunSession.morning.scheduledHour * 60 + RunSession.morning.scheduledMinute
    let afternoonMinutes = RunSession.afternoon.scheduledHour * 60 + RunSession.afternoon.scheduledMinute

    if today.session == .morning, currentMinutes < afternoonMinutes {
      return String(localized: "Next read at \(RunSession.afternoon.timeLabel)", bundle: .module)
    } else if currentMinutes < morningMinutes {
      return String(localized: "Next read at \(RunSession.morning.timeLabel)", bundle: .module)
    }
    return nil
  }
}

/// A single change driver: factor name, direction, and the before → after factor scores.
private struct DriverRow: View {
  let delta: FactorDelta

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: delta.kind.systemImage)
        .font(.system(size: 13, weight: .semibold))
        .foregroundStyle(Color.appTeal)
        .frame(width: 18)
      VStack(alignment: .leading, spacing: 1) {
        Text(delta.kind.title)
          .font(.system(.subheadline, design: .serif).weight(.semibold))
          .foregroundStyle(Color.appInk)
        Text(FeatureSupport.directionWord(for: delta))
          .font(.footnote)
          .foregroundStyle(.secondary)
      }
      Spacer(minLength: 8)
      Text("\(Int((delta.before * 100).rounded())) → \(Int((delta.after * 100).rounded()))")
        .font(.appNumber(14, weight: .semibold))
        .foregroundStyle(delta.delta >= 0 ? Color.appPositive : Color.appCaution)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(delta.kind.title) \(FeatureSupport.directionWord(for: delta)), \(Int((delta.before * 100).rounded())) to \(Int((delta.after * 100).rounded()))"
    )
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      NavigationStack {
        TodayView()
      }
    }
  }
#endif
