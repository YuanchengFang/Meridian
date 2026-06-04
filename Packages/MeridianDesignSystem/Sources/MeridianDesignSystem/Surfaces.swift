import SwiftUI

// MARK: - Screen background

public struct AppBackground: View {
  public init() {}
  public var body: some View {
    Color.appBackground.ignoresSafeArea()
  }
}

public struct AppScreenBackgroundModifier: ViewModifier {
  public func body(content: Content) -> some View {
    content.background(AppBackground())
  }
}

public extension View {
  /// Paints the warm cream background behind a screen.
  func appScreenBackground() -> some View {
    modifier(AppScreenBackgroundModifier())
  }
}

// MARK: - Card surface

public struct SoftCardModifier: ViewModifier {
  var padding: CGFloat
  var cornerRadius: CGFloat

  public func body(content: Content) -> some View {
    content
      .padding(padding)
      .background(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .fill(Color.appCard)
          .shadow(color: Color.appInk.opacity(0.06), radius: 10, x: 0, y: 4)
      )
      .overlay(
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
          .strokeBorder(Color.appInk.opacity(0.06), lineWidth: 1)
      )
      .compositingGroup()
  }
}

public extension View {
  /// Wraps the view in a soft, raised "paper" card.
  func softCard(padding: CGFloat = 14, cornerRadius: CGFloat = 22) -> some View {
    modifier(SoftCardModifier(padding: padding, cornerRadius: cornerRadius))
  }
}

// MARK: - Chip / pill

public struct ChipModifier: ViewModifier {
  public func body(content: Content) -> some View {
    content
      .font(.system(.footnote, design: .rounded).weight(.medium))
      .foregroundStyle(Color.appInk.opacity(0.75))
      .padding(.horizontal, 14)
      .padding(.vertical, 8)
      .background(Capsule(style: .continuous).fill(Color.appChip))
  }
}

public extension View {
  func chip() -> some View {
    modifier(ChipModifier())
  }
}
