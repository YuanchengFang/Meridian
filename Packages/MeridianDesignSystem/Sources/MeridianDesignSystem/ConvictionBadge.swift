import MeridianModels
import SwiftUI

/// A small capsule badge communicating how strongly Meridian stands behind the pick.
public struct ConvictionBadge: View {
  let conviction: Conviction

  public init(_ conviction: Conviction) {
    self.conviction = conviction
  }

  private var tint: Color {
    switch conviction {
    case .high: .appPositive
    case .moderate: .appTeal
    case .low: .appCaution
    }
  }

  public var body: some View {
    HStack(spacing: 6) {
      Image(systemName: conviction.systemImage)
        .font(.system(size: 12, weight: .semibold))
      Text(conviction.label)
        .font(.system(.footnote, design: .rounded).weight(.semibold))
    }
    .foregroundStyle(tint)
    .padding(.horizontal, 12)
    .padding(.vertical, 7)
    .background(Capsule(style: .continuous).fill(tint.opacity(0.14)))
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(conviction.label)
  }
}
