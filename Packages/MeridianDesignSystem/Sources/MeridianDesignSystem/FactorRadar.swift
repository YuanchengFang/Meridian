import MeridianModels
import SwiftUI

/// A radar/spider chart plotting five factor scores on radial axes. Rounder shapes mean balanced
/// attractiveness; spiky shapes reveal which factors pull weight.
public struct FactorRadar: View {
  let factors: [FactorScore]
  let comparison: [FactorScore]?
  let diameter: CGFloat

  public init(factors: [FactorScore], comparison: [FactorScore]? = nil, diameter: CGFloat = 180) {
    self.factors = factors
    self.comparison = comparison
    self.diameter = diameter
  }

  private var sorted: [FactorScore] {
    FactorKind.allCases.compactMap { kind in factors.first { $0.kind == kind } }
  }

  private var sortedComparison: [FactorScore] {
    guard let comparison else { return [] }
    return FactorKind.allCases.compactMap { kind in comparison.first { $0.kind == kind } }
  }

  public var body: some View {
    Canvas { context, size in
      let center = CGPoint(x: size.width / 2, y: size.height / 2)
      let radius = min(size.width, size.height) / 2 - 20
      let items = sorted
      let count = items.count
      guard count >= 3 else { return }
      let step = (2 * .pi) / Double(count)

      for ring in [0.25, 0.5, 0.75, 1.0] {
        var p = Path()
        p.addEllipse(in: CGRect(
          x: center.x - radius * ring,
          y: center.y - radius * ring,
          width: radius * ring * 2,
          height: radius * ring * 2
        ))
        context.stroke(p, with: .color(Color.appInk.opacity(0.06)), lineWidth: 0.5)
      }

      for i in 0 ..< count {
        let angle = Double(i) * step - .pi / 2
        let end = CGPoint(x: center.x + cos(angle) * radius, y: center.y + sin(angle) * radius)
        var axis = Path()
        axis.move(to: center)
        axis.addLine(to: end)
        context.stroke(axis, with: .color(Color.appInk.opacity(0.06)), lineWidth: 0.5)
      }

      // Comparison shape (dashed, amber)
      let compItems = sortedComparison
      if !compItems.isEmpty {
        var compShape = Path()
        for (i, factor) in compItems.enumerated() {
          let angle = Double(i) * step - .pi / 2
          let pt = CGPoint(
            x: center.x + cos(angle) * radius * factor.value,
            y: center.y + sin(angle) * radius * factor.value
          )
          if i == 0 { compShape.move(to: pt) } else { compShape.addLine(to: pt) }
        }
        compShape.closeSubpath()
        context.fill(compShape, with: .color(Color.appCaution.opacity(0.08)))
        context.stroke(
          compShape,
          with: .color(Color.appCaution.opacity(0.5)),
          style: StrokeStyle(lineWidth: 1.5, dash: [4, 3])
        )
      }

      // Primary shape (solid, teal)
      var shape = Path()
      for (i, factor) in items.enumerated() {
        let angle = Double(i) * step - .pi / 2
        let pt = CGPoint(
          x: center.x + cos(angle) * radius * factor.value,
          y: center.y + sin(angle) * radius * factor.value
        )
        if i == 0 { shape.move(to: pt) } else { shape.addLine(to: pt) }
      }
      shape.closeSubpath()
      context.fill(shape, with: .color(Color.appTeal.opacity(0.12)))
      context.stroke(shape, with: .color(Color.appTeal), style: StrokeStyle(lineWidth: 2, lineJoin: .round))

      for (i, factor) in items.enumerated() {
        let angle = Double(i) * step - .pi / 2
        let pt = CGPoint(
          x: center.x + cos(angle) * radius * factor.value,
          y: center.y + sin(angle) * radius * factor.value
        )
        var dot = Path()
        dot.addEllipse(in: CGRect(x: pt.x - 3, y: pt.y - 3, width: 6, height: 6))
        context.fill(dot, with: .color(Color.appTeal))

        let labelR = radius + 14
        let labelPt = CGPoint(x: center.x + cos(angle) * labelR, y: center.y + sin(angle) * labelR)
        let text = Text(factor.kind.title)
          .font(.system(.caption2, design: .rounded).weight(.medium))
          .foregroundStyle(Color.appInk.opacity(0.6))
        context.draw(context.resolve(text), at: labelPt, anchor: .center)
      }
    }
    .frame(width: diameter, height: diameter)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(accessibilityDescription)
  }

  private var accessibilityDescription: String {
    let parts = sorted.map { "\($0.kind.title) \(Int(($0.value * 100).rounded()))" }
    var desc = "Factor radar: " + parts.joined(separator: ", ")
    if !sortedComparison.isEmpty {
      let compParts = sortedComparison.map { "\($0.kind.title) \(Int(($0.value * 100).rounded()))" }
      desc += ". Comparison: " + compParts.joined(separator: ", ")
    }
    return desc
  }
}

#if DEBUG
  #Preview {
    FactorRadar(factors: [
      FactorScore(kind: .valuation, value: 0.72, weight: 0.35, detail: ""),
      FactorScore(kind: .riskPremium, value: 0.85, weight: 0.25, detail: ""),
      FactorScore(kind: .trend, value: 0.95, weight: 0.20, detail: ""),
      FactorScore(kind: .income, value: 0.45, weight: 0.10, detail: ""),
      FactorScore(kind: .macro, value: 0.60, weight: 0.10, detail: "")
    ])
    .padding(40)
    .background(Color.appBackground)
  }
#endif
