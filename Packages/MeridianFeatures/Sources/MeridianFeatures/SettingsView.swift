import Foundation
import MeridianDesignSystem
import MeridianServices
import SwiftUI

/// App preferences and the standing disclaimer. Owns only view-local state; notification scheduling is
/// delegated to `NotificationScheduler` from the services layer.
public struct SettingsView: View {
  @Environment(RecommendationStore.self) private var store
  @State private var scheduler = NotificationScheduler()
  @State private var notificationsEnabled = false
  @State private var showingExport = false

  public init() {}

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SerifPageHeader(
          LocalizedStringKey(String(localized: "Settings", bundle: .module)),
          subtitle: LocalizedStringKey(
            String(localized: "Notifications, data and the fine print", bundle: .module)
          )
        )

        notificationsCard
        dataSourceCard
        exportCard
        privacyCard
        disclaimerCard
        #if DEBUG
          debugCard
        #endif
        versionFooter
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(Text("Settings", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .task {
      notificationsEnabled = await scheduler.isAuthorized()
    }
  }

  // MARK: - Cards

  private var notificationsCard: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(isOn: notificationsBinding) {
        VStack(alignment: .leading, spacing: 3) {
          Text("Daily reminders", bundle: .module)
            .font(.system(.body, design: .serif).weight(.semibold))
            .foregroundStyle(Color.appInk)
          Text("A nudge at 10:00 and 14:30 when each read is ready.", bundle: .module)
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
      .tint(Color.appAccent)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private var notificationsBinding: Binding<Bool> {
    Binding(
      get: { notificationsEnabled },
      set: { newValue in
        if newValue {
          Task {
            let granted = await scheduler.requestAuthorization()
            notificationsEnabled = granted
            if granted { scheduler.scheduleDailyRuns() }
          }
        } else {
          notificationsEnabled = false
        }
      }
    )
  }

  private var dataSourceCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label {
        Text("Data source", bundle: .module)
      } icon: {
        Image(systemName: "shippingbox")
      }
      .font(.system(.subheadline, design: .rounded).weight(.semibold))
      .foregroundStyle(Color.appTeal)
      Text(
        "Meridian ships with a bundled dataset so it always works offline. When a live quote is available it is used and cached; otherwise the most recent cached or bundled figures are shown, and reads are marked accordingly.",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
      Text("Fundamentals reference: May 2026", bundle: .module)
        .font(.footnote)
        .foregroundStyle(.secondary)
      let summary = store.provenanceSummary
      if summary.live + summary.cached + summary.seed > 0 {
        HStack(spacing: 12) {
          provenanceDot(label: "Live", count: summary.live, color: .appPositive)
          provenanceDot(label: "Cached", count: summary.cached, color: .appTeal)
          provenanceDot(label: "Seed", count: summary.seed, color: .appCaution)
        }
        .padding(.top, 4)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private func provenanceDot(label: String, count: Int, color: Color) -> some View {
    HStack(spacing: 4) {
      Circle().fill(color).frame(width: 6, height: 6)
      Text("\(count) \(label)")
        .font(.system(.caption2, design: .rounded))
        .foregroundStyle(.secondary)
    }
  }

  private var exportCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label {
        Text("Export history", bundle: .module)
      } icon: {
        Image(systemName: "square.and.arrow.up")
      }
      .font(.system(.subheadline, design: .rounded).weight(.semibold))
      .foregroundStyle(Color.appTeal)
      Text(
        "Share your recommendation history as CSV for analysis in spreadsheets.",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
      if !store.history.isEmpty {
        ShareLink(item: csvExport()) {
          Text("Export \(store.history.count) runs", bundle: .module)
        }
        .buttonStyle(.softPill)
        .fixedSize()
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private func csvExport() -> String {
    var csv = "Date,Session,Winner,Score,Rank Count\n"
    for run in store.history {
      let date = run.date.formatted(.iso8601.year().month().day())
      let session = run.session.rawValue
      let winner = run.winnerID
      let score = run.winner.map { "\(Int(($0.attractiveness * 100).rounded()))" } ?? ""
      let count = "\(run.ranked.count)"
      csv += "\(date),\(session),\(winner),\(score),\(count)\n"
    }
    return csv
  }

  private var privacyCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label {
        Text("Privacy", bundle: .module)
      } icon: {
        Image(systemName: "lock.shield")
      }
      .font(.system(.subheadline, design: .rounded).weight(.semibold))
      .foregroundStyle(Color.appPositive)
      Text(
        "Meridian does not collect, store, or transmit any personal data. All scoring happens on-device. Market data is fetched anonymously from public APIs.",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private var disclaimerCard: some View {
    VStack(alignment: .leading, spacing: 8) {
      Label {
        Text("Not financial advice", bundle: .module)
      } icon: {
        Image(systemName: "exclamationmark.bubble")
      }
      .font(.system(.subheadline, design: .rounded).weight(.semibold))
      .foregroundStyle(Color.appCaution)
      Text(
        "Meridian is an educational tool. Its scores are reproducible signals derived from public fundamentals, not recommendations to buy or sell. Do your own research and consider professional advice before investing.",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private var versionFooter: some View {
    VStack(spacing: 4) {
      Text("Meridian \(appVersion)")
        .font(.footnote)
        .foregroundStyle(.secondary)
      if let lastRefresh = store.lastSuccessfulRefresh {
        HStack(spacing: 4) {
          Text("Last updated:", bundle: .module)
          Text(lastRefresh, style: .relative)
          Text("ago", bundle: .module)
        }
        .font(.caption2)
        .foregroundStyle(.tertiary)
      }
      Text("\(store.history.count) reads tracked", bundle: .module)
        .font(.caption2)
        .foregroundStyle(.tertiary)
      Text("Made with care in Shanghai", bundle: .module)
        .font(.caption2)
        .foregroundStyle(.quaternary)
        .padding(.top, 2)
    }
    .frame(maxWidth: .infinity, alignment: .center)
    .padding(.top, 4)
  }

  #if DEBUG
    private var debugCard: some View {
      VStack(alignment: .leading, spacing: 8) {
        Label {
          Text("Debug", bundle: .module)
        } icon: {
          Image(systemName: "hammer")
        }
        .font(.system(.subheadline, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appCaution)
        Button("Force Refresh (bypass debounce)") {
          Task { await store.refresh(session: nil, now: .now) }
        }
        .buttonStyle(.softPill)
        .fixedSize()
        Text("History: \(store.history.count) runs")
          .font(.caption)
          .foregroundStyle(.secondary)
        Text(
          "Provenance: \(store.provenanceSummary.live)L / \(store.provenanceSummary.cached)C / \(store.provenanceSummary.seed)S"
        )
        .font(.caption)
        .foregroundStyle(.secondary)
        if let duration = store.lastRefreshDuration {
          Text("Last refresh: \(String(format: "%.1fs", duration))")
            .font(.caption)
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .softCard(padding: 18)
    }
  #endif

  private var appVersion: String {
    let info = Bundle.main.infoDictionary
    let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
    let build = info?["CFBundleVersion"] as? String ?? "1"
    return "\(short) (\(build))"
  }
}

#if DEBUG
  #Preview {
    NavigationStack {
      SettingsView()
    }
  }
#endif
