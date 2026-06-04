import MeridianModels
import SwiftUI

/// A single factor's contribution, rendered as a labelled horizontal bar with its self-documenting detail
/// sentence beneath. The bar length encodes the normalized factor `value` (0...1); a faint tick marks the
/// neutral 0.5 midpoint so "cheap vs rich" reads at a glance.
public struct FactorBar: View {
  let factor: FactorScore

  public init(_ factor: FactorScore) {
    self.factor = factor
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 8) {
        Image(systemName: factor.kind.systemImage)
          .font(.system(size: 13, weight: .semibold))
          .foregroundStyle(Color.appTeal)
          .frame(width: 18)
        Text(factor.kind.title)
          .font(.system(.subheadline, design: .serif).weight(.semibold))
          .foregroundStyle(Color.appInk)
        Spacer(minLength: 8)
        Text("\(Int((factor.value * 100).rounded()))")
          .font(.appNumber(15, weight: .semibold))
          .foregroundStyle(Color.appInk.opacity(0.7))
      }

      GeometryReader { geo in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.appInk.opacity(0.06))
          Capsule()
            .fill(Color.appAccent)
            .frame(width: max(6, geo.size.width * factor.value))
          Rectangle()
            .fill(Color.appInk.opacity(0.18))
            .frame(width: 1)
            .offset(x: geo.size.width * 0.5)
        }
      }
      .frame(height: 8)

      Text(factor.detail)
        .font(.footnote)
        .foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(factor.kind.title): \(Int((factor.value * 100).rounded())) out of 100")
    .accessibilityValue(factor.detail)
  }
}
