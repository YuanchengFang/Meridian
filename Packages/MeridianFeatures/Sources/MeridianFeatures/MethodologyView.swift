import MeridianDesignSystem
import MeridianModels
import SwiftUI

/// A static, editorial explanation of how Meridian scores indices: the five transparent factors and the
/// conviction / risk logic, in plain language. No data dependency — it documents the method itself.
public struct MethodologyView: View {
  public init() {}

  public var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        SerifPageHeader(
          LocalizedStringKey(String(localized: "Methodology", bundle: .module)),
          subtitle: LocalizedStringKey(
            String(localized: "Five transparent factors — no black box", bundle: .module)
          )
        )

        intro
        factorsCard
        convictionCard
        risksCard
      }
      .padding(.horizontal, 20)
      .padding(.bottom, 32)
    }
    .appScreenBackground()
    .navigationTitle(Text("Methodology", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
  }

  private var intro: some View {
    Text(
      "Twice a day Meridian scores every index on five factors, each normalised to a 0–100 scale where higher means more attractive to buy now. A weighted blend produces the Buy Attractiveness Score, and the highest score is the pick. Every number is reproducible from the formulas below — there is no AI in the scoring path.",
      bundle: .module
    )
    .font(.system(.body, design: .serif))
    .foregroundStyle(Color.appInk.opacity(0.85))
    .fixedSize(horizontal: false, vertical: true)
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private var factorsCard: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("The five factors", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      ForEach(FactorKind.allCases) { kind in
        factorRow(kind)
        if kind != FactorKind.allCases.last {
          Divider().overlay(Color.appInk.opacity(0.06))
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private func factorRow(_ kind: FactorKind) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: kind.systemImage)
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(Color.appTeal)
        .frame(width: 24)
      VStack(alignment: .leading, spacing: 3) {
        HStack {
          Text(kind.title)
            .font(.system(.body, design: .serif).weight(.semibold))
            .foregroundStyle(Color.appInk)
          Spacer()
          Text("\(Int((kind.defaultWeight * 100).rounded()))%")
            .font(.appNumber(15, weight: .semibold))
            .foregroundStyle(Color.appAccent)
        }
        GeometryReader { geo in
          Capsule()
            .fill(Color.appAccent.opacity(0.2))
            .frame(width: geo.size.width)
            .overlay(alignment: .leading) {
              Capsule()
                .fill(Color.appAccent)
                .frame(width: geo.size.width * kind.defaultWeight / 0.35)
            }
        }
        .frame(height: 4)
        Text(kind.blurb)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(kind.title), weight \(Int((kind.defaultWeight * 100).rounded())) percent")
    .accessibilityValue(kind.blurb)
  }

  private var convictionCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Conviction", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      Text(
        "Conviction reflects how far the pick leads the runner-up. A comfortable lead reads as high conviction; a near-tie reads as low. When the pick flips on a transient factor — trend or macro — Meridian steps the conviction down a notch, because shorter-term signals reverse more easily.",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
      HStack(spacing: 10) {
        ForEach(Conviction.allCases, id: \.self) { conviction in
          ConvictionBadge(conviction)
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }

  private var risksCard: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Risk checks", bundle: .module)
        .font(.appHeadline)
        .foregroundStyle(Color.appInk)
      Text(
        "When the afternoon pick differs from the morning, Meridian runs a short risk checklist and surfaces any that fire:",
        bundle: .module
      )
      .font(.system(.body, design: .serif))
      .foregroundStyle(Color.appInk.opacity(0.85))
      .fixedSize(horizontal: false, vertical: true)
      ForEach(RiskFlag.allCases) { flag in
        RiskCallout(flag)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .softCard(padding: 18)
  }
}

#if DEBUG
  #Preview {
    NavigationStack {
      MethodologyView()
    }
  }
#endif
