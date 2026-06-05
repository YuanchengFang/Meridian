import MeridianModels
import SwiftUI

/// A single risk flag rendered as an icon + title + explanatory detail. Used in the change/risk section.
public struct RiskCallout: View {
  let flag: RiskFlag

  public init(_ flag: RiskFlag) {
    self.flag = flag
  }

  public var body: some View {
    HStack(alignment: .top, spacing: 12) {
      Image(systemName: flag.systemImage)
        .font(.system(size: 15, weight: .semibold))
        .foregroundStyle(Color.appCaution)
        .frame(width: 22)
      VStack(alignment: .leading, spacing: 2) {
        Text(flag.title)
          .font(.system(.subheadline, design: .serif).weight(.semibold))
          .foregroundStyle(Color.appInk)
        Text(flag.detail)
          .font(.footnote)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Risk: \(flag.title)")
    .accessibilityValue(flag.detail)
  }
}
