import MeridianDesignSystem
import MeridianModels
import MeridianServices
import SwiftUI

/// A side-by-side comparison of two indices across all five factors. Accessed from the Market Overview
/// by selecting two indices. Shows which factors favor each index and by how much.
public struct CompareView: View {
  @Environment(RecommendationStore.self) private var store
  let leftID: String
  let rightID: String

  public init(leftID: String, rightID: String) {
    self.leftID = leftID
    self.rightID = rightID
  }

  private var leftResult: IndexResult? {
    store.today?.ranked.first { $0.indexID == leftID }
  }

  private var rightResult: IndexResult? {
    store.today?.ranked.first { $0.indexID == rightID }
  }

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        header
        if let left = leftResult, let right = rightResult {
          verdictBanner(left: left, right: right)
          scoreComparison(left: left, right: right)
          radarOverlay(left: left, right: right)
          factorComparison(left: left, right: right)
        }
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(Text("Compare", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if let left = leftResult, let right = rightResult {
        ShareLink(item: compareShareText(left: left, right: right)) {
          Image(systemName: "square.and.arrow.up")
        }
        .buttonStyle(.circleIcon)
      }
    }
  }

  private func compareShareText(left: IndexResult, right: IndexResult) -> String {
    let lInfo = FeatureSupport.display(for: leftID)
    let rInfo = FeatureSupport.display(for: rightID)
    let lScore = Int((left.attractiveness * 100).rounded())
    let rScore = Int((right.attractiveness * 100).rounded())
    return "\(lInfo.name) (\(lScore)) vs \(rInfo.name) (\(rScore)) — via Meridian"
  }

  // MARK: - Header

  private var header: some View {
    HStack(spacing: 0) {
      indexLabel(leftID)
      Text("vs", bundle: .module)
        .font(.system(.footnote, design: .rounded).weight(.semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
      indexLabel(rightID)
    }
    .frame(maxWidth: .infinity)
    .padding(.top, 8)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "Comparing \(FeatureSupport.display(for: leftID).name) versus \(FeatureSupport.display(for: rightID).name)"
    )
  }

  private func indexLabel(_ id: String) -> some View {
    let info = FeatureSupport.display(for: id)
    return NavigationLink(value: RouterDestination.indexDetail(indexID: id)) {
      VStack(spacing: 4) {
        Text(info.flag).font(.system(size: 28))
        Text(info.shortName)
          .font(.system(.subheadline, design: .serif).weight(.semibold))
          .foregroundStyle(Color.appInk)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
    }
    .buttonStyle(.plain)
    .frame(maxWidth: .infinity)
  }

  // MARK: - Score comparison

  private func scoreComparison(left: IndexResult, right: IndexResult) -> some View {
    VStack(spacing: 12) {
      HStack(spacing: 16) {
        scoreColumn(result: left, isLeading: left.attractiveness >= right.attractiveness)
        scoreColumn(result: right, isLeading: right.attractiveness > left.attractiveness)
      }
      GeometryReader { geo in
        let total = left.attractiveness + right.attractiveness
        let leftWidth = total > 0 ? geo.size.width * (left.attractiveness / total) : geo.size.width / 2
        HStack(spacing: 2) {
          Capsule().fill(Color.appTeal).frame(width: leftWidth, height: 6)
          Capsule().fill(Color.appCaution.opacity(0.5)).frame(height: 6)
        }
      }
      .frame(height: 6)
    }
    .softCard(padding: 14)
  }

  private func scoreColumn(result: IndexResult, isLeading: Bool) -> some View {
    VStack(spacing: 4) {
      Text("\(Int((result.attractiveness * 100).rounded()))")
        .font(.appNumber(28, weight: .bold))
        .foregroundStyle(isLeading ? Color.appAccent : Color.appInk.opacity(0.5))
      Text("Rank #\(result.rank)", bundle: .module)
        .font(.system(.caption, design: .rounded).weight(.medium))
        .foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity)
  }

  // MARK: - Verdict

  private func verdictBanner(left: IndexResult, right: IndexResult) -> some View {
    let leftWins = left.attractiveness > right.attractiveness
    let winnerInfo = FeatureSupport.display(for: leftWins ? leftID : rightID)
    let diff = abs(left.attractiveness - right.attractiveness)
    let leftFactorsWon = FactorKind.allCases.count(where: {
      (left.factor($0)?.value ?? 0) > (right.factor($0)?.value ?? 0)
    })
    let rightFactorsWon = 5 - leftFactorsWon

    return HStack(spacing: 10) {
      Image(systemName: "trophy.fill")
        .font(.system(size: 14))
        .foregroundStyle(Color.appAccent)
      VStack(alignment: .leading, spacing: 2) {
        Text(
          "\(winnerInfo.name) leads by \(FeatureSupport.marginPoints(diff)) points",
          bundle: .module
        )
        .font(.system(.subheadline, design: .serif).weight(.medium))
        .foregroundStyle(Color.appInk)
        Text(
          "Wins \(leftWins ? leftFactorsWon : rightFactorsWon) of 5 factors",
          bundle: .module
        )
        .font(.system(.caption, design: .rounded))
        .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(14)
    .background(
      RoundedRectangle(cornerRadius: 14, style: .continuous)
        .fill(Color.appAccent.opacity(0.08))
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(winnerInfo.name) leads by \(FeatureSupport.marginPoints(diff)) points, winning \(leftWins ? leftFactorsWon : rightFactorsWon) of 5 factors"
    )
  }

  // MARK: - Radar overlay

  private func radarOverlay(left: IndexResult, right: IndexResult) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text("Shape comparison", bundle: .module)
        .font(.system(.subheadline, design: .rounded).weight(.semibold))
        .foregroundStyle(Color.appInk.opacity(0.7))
      HStack(spacing: 12) {
        Circle().fill(Color.appTeal).frame(width: 8, height: 8)
        Text(FeatureSupport.display(for: leftID).shortName)
          .font(.caption)
          .foregroundStyle(.secondary)
        Circle().fill(Color.appCaution.opacity(0.5)).frame(width: 8, height: 8)
        Text(FeatureSupport.display(for: rightID).shortName)
          .font(.caption)
          .foregroundStyle(.secondary)
      }
      FactorRadar(factors: left.factors, comparison: right.factors, diameter: 200)
        .frame(maxWidth: .infinity)
    }
    .softCard(padding: 18)
  }

  // MARK: - Factor-by-factor

  private func factorComparison(left: IndexResult, right: IndexResult) -> some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Factor-by-factor", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      ForEach(FactorKind.allCases) { kind in
        factorRow(kind: kind, left: left, right: right)
        if kind != FactorKind.allCases.last {
          Divider().overlay(Color.appInk.opacity(0.06))
        }
      }
    }
    .softCard(padding: 18)
  }

  private func factorRow(kind: FactorKind, left: IndexResult, right: IndexResult) -> some View {
    let lv = left.factor(kind)?.value
    let rv = right.factor(kind)?.value
    let ls = lv.map { "\(Int(($0 * 100).rounded()))" } ?? "n/a"
    let rs = rv.map { "\(Int(($0 * 100).rounded()))" } ?? "n/a"
    return HStack(spacing: 8) {
      factorValue(lv, leadsWith: (lv ?? 0) >= (rv ?? 0))
      VStack(spacing: 2) {
        Image(systemName: kind.systemImage)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Color.appTeal)
        Text(kind.title)
          .font(.system(.caption2, design: .rounded).weight(.medium))
          .foregroundStyle(.secondary)
      }
      .frame(width: 60)
      factorValue(rv, leadsWith: (rv ?? 0) > (lv ?? 0))
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(kind.title): \(ls) vs \(rs)")
  }

  private func factorValue(_ value: Double?, leadsWith: Bool) -> some View {
    Group {
      if let value {
        Text("\(Int((value * 100).rounded()))")
          .font(.appNumber(16, weight: .semibold))
          .foregroundStyle(leadsWith ? Color.appAccent : Color.appInk.opacity(0.5))
      } else {
        Text("—")
          .font(.appNumber(16, weight: .semibold))
          .foregroundStyle(Color.appInk.opacity(0.2))
      }
    }
    .frame(maxWidth: .infinity)
  }
}

#if DEBUG
  #Preview {
    PreviewHost {
      NavigationStack {
        CompareView(leftID: "hsi", rightID: "csi300")
      }
    }
  }
#endif
