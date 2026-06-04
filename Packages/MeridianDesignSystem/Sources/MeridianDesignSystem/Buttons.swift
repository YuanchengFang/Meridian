import SwiftUI

// MARK: - Pill button styles

public struct InkPillButtonStyle: ButtonStyle {
  public init() {}
  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(.body, design: .rounded).weight(.semibold))
      .foregroundStyle(Color.appCard)
      .padding(.horizontal, 26)
      .padding(.vertical, 14)
      .frame(maxWidth: .infinity)
      .background(Capsule(style: .continuous).fill(Color.appInk))
      .opacity(configuration.isPressed ? 0.85 : 1)
      .scaleEffect(configuration.isPressed ? 0.98 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

public extension ButtonStyle where Self == InkPillButtonStyle {
  static var inkPill: InkPillButtonStyle {
    InkPillButtonStyle()
  }
}

public struct SoftPillButtonStyle: ButtonStyle {
  public init() {}
  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(.body, design: .rounded).weight(.medium))
      .foregroundStyle(Color.appInk)
      .padding(.horizontal, 22)
      .padding(.vertical, 12)
      .background(Capsule(style: .continuous).fill(Color.appCard))
      .overlay(Capsule(style: .continuous).strokeBorder(Color.appInk.opacity(0.08), lineWidth: 1))
      .opacity(configuration.isPressed ? 0.85 : 1)
  }
}

public extension ButtonStyle where Self == SoftPillButtonStyle {
  static var softPill: SoftPillButtonStyle {
    SoftPillButtonStyle()
  }
}

// MARK: - Circular icon button (top bar)

public struct CircleIconButtonStyle: ButtonStyle {
  var diameter: CGFloat
  public init(diameter: CGFloat = 36) {
    self.diameter = diameter
  }

  public func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 15, weight: .medium))
      .foregroundStyle(Color.appInk)
      .frame(width: diameter, height: diameter)
      .background(Circle().fill(Color.appCard))
      .overlay(Circle().strokeBorder(Color.appInk.opacity(0.08), lineWidth: 1))
      .contentShape(Circle())
      .frame(width: max(diameter, 44), height: max(diameter, 44))
      .opacity(configuration.isPressed ? 0.8 : 1)
  }
}

public extension ButtonStyle where Self == CircleIconButtonStyle {
  static var circleIcon: CircleIconButtonStyle {
    CircleIconButtonStyle()
  }
}
