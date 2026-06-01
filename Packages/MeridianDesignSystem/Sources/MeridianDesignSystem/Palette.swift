import SwiftUI

// MARK: - Palette

/// Meridian's warm, editorial palette — cream paper, soft cards, amber + dusty-teal accents.
/// Ported from the project's reference design language and shared by the app and its widgets.
public extension Color {
  /// Warm cream/beige background used behind every screen.
  static let appBackground = Color(red: 0.945, green: 0.928, blue: 0.878)
  /// Soft off-white used for raised surfaces (cards, sheets).
  static let appCard = Color(red: 0.996, green: 0.988, blue: 0.965)
  /// Slightly cooler off-white used for inner pills/chips.
  static let appChip = Color(red: 0.918, green: 0.902, blue: 0.855)
  /// Primary editorial accent — amber / mustard.
  static let appAccent = Color(red: 0.910, green: 0.624, blue: 0.227)
  /// Calm secondary accent — dusty teal.
  static let appTeal = Color(red: 0.498, green: 0.682, blue: 0.659)
  /// Soft warm orange used for tags and highlights.
  static let appWarmTag = Color(red: 0.945, green: 0.776, blue: 0.620)
  /// Near-black ink used for primary text and CTA buttons.
  static let appInk = Color(red: 0.110, green: 0.106, blue: 0.098)

  /// A muted positive (sage) and caution (clay) for risk/score accents that stay within the palette.
  static let appPositive = Color(red: 0.420, green: 0.604, blue: 0.486)
  static let appCaution = Color(red: 0.804, green: 0.451, blue: 0.290)
}
