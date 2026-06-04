import SwiftUI
#if canImport(UIKit)
  import UIKit
#endif

// MARK: - Typography

public extension Font {
  static func serifTitle(_ size: CGFloat = 34, weight: Font.Weight = .bold) -> Font {
    .system(size: size, weight: weight, design: .serif)
  }

  // Anchored to text styles (not fixed point sizes) so the editorial display type honours Dynamic Type.
  static let appLargeTitle: Font = .system(.largeTitle, design: .serif).weight(.bold)
  static let appTitle: Font = .system(.title2, design: .serif).weight(.semibold)
  static let appHeadline: Font = .system(.headline, design: .serif)
  /// Rounded numerals for scores and prices, respecting Dynamic Type scaling on iOS.
  static func appNumber(_ size: CGFloat = 20, weight: Font.Weight = .semibold) -> Font {
    #if canImport(UIKit)
      let scaledSize = UIFontMetrics(forTextStyle: .body).scaledValue(for: size)
      return .system(size: scaledSize, weight: weight, design: .rounded)
    #else
      return .system(size: size, weight: weight, design: .rounded)
    #endif
  }
}
