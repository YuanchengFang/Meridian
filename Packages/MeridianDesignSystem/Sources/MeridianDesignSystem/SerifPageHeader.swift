import SwiftUI

/// The serif display header used at the top of primary screens.
public struct SerifPageHeader: View {
  let title: LocalizedStringKey
  let subtitle: LocalizedStringKey?

  public init(_ title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
    self.title = title
    self.subtitle = subtitle
  }

  public var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title)
        .font(.appLargeTitle)
        .foregroundStyle(Color.appInk)
      if let subtitle {
        Text(subtitle)
          .font(.callout)
          .foregroundStyle(.secondary)
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(.horizontal, 20)
    .padding(.top, 8)
    .padding(.bottom, 12)
  }
}
