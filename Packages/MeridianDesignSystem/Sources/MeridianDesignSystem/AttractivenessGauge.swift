import SwiftUI

/// A circular gauge for a `0...1` Buy Attractiveness Score. Amber ring on a faint track, with the score
/// rendered as a percentage in rounded numerals at the center.
public struct AttractivenessGauge: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let score: Double
  let diameter: CGFloat
  let lineWidth: CGFloat
  @State private var animatedScore: Double = 0

  public init(score: Double, diameter: CGFloat = 96, lineWidth: CGFloat = 10) {
    self.score = max(0, min(1, score))
    self.diameter = diameter
    self.lineWidth = lineWidth
  }

  private var scoreText: String {
    "\(Int((score * 100).rounded()))"
  }

  public var body: some View {
    ZStack {
      Circle()
        .stroke(Color.appInk.opacity(0.08), lineWidth: lineWidth)
      Circle()
        .trim(from: 0, to: animatedScore)
        .stroke(
          Color.appAccent,
          style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
        )
        .rotationEffect(.degrees(-90))
      VStack(spacing: 0) {
        Text("\(Int((score * 100).rounded()))")
          .font(.appNumber(diameter * 0.30, weight: .bold))
          .foregroundStyle(Color.appInk)
          .minimumScaleFactor(0.6)
          .contentTransition(.numericText())
        Text("/ 100", bundle: .module)
          .font(.appNumber(diameter * 0.12, weight: .medium))
          .foregroundStyle(.secondary)
      }
    }
    .frame(width: diameter, height: diameter)
    .accessibilityElement()
    .accessibilityLabel(Text("Buy attractiveness", bundle: .module))
    .accessibilityValue(Text("\(scoreText) out of 100", bundle: .module))
    .onAppear {
      if reduceMotion {
        animatedScore = score
      } else {
        withAnimation(.easeOut(duration: 0.8)) {
          animatedScore = score
        }
      }
    }
    .onChange(of: score) { _, newValue in
      if reduceMotion {
        animatedScore = newValue
      } else {
        withAnimation(.easeInOut(duration: 0.4)) {
          animatedScore = newValue
        }
      }
    }
  }
}
