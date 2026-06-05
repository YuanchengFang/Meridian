import SwiftUI

/// A minimal line chart for a series of values (e.g. recent closes), drawn in the teal accent. No axes,
/// no labels — purely a texture that hints at the recent path.
public struct Sparkline: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let values: [Double]
  let lineWidth: CGFloat
  @State private var drawProgress: CGFloat = 0

  public init(values: [Double], lineWidth: CGFloat = 2) {
    self.values = values
    self.lineWidth = lineWidth
  }

  public var body: some View {
    GeometryReader { geo in
      let path = linePath(in: geo.size)
      ZStack {
        path
          .trim(from: 0, to: drawProgress)
          .stroke(Color.appTeal, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
      }
    }
    .accessibilityHidden(true)
    .onAppear {
      if reduceMotion {
        drawProgress = 1
        return
      }
      withAnimation(.easeOut(duration: 0.6)) {
        drawProgress = 1
      }
    }
  }

  private func linePath(in size: CGSize) -> Path {
    var path = Path()
    guard values.count > 1 else { return path }
    let minV = values.min() ?? 0
    let maxV = values.max() ?? 1
    let range = max(maxV - minV, .ulpOfOne)
    let stepX = size.width / CGFloat(values.count - 1)
    for (i, v) in values.enumerated() {
      let x = CGFloat(i) * stepX
      let y = size.height * (1 - CGFloat((v - minV) / range))
      let point = CGPoint(x: x, y: y)
      if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
    }
    return path
  }
}
