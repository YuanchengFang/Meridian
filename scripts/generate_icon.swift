#!/usr/bin/env swift
// Generates Meridian's 1024×1024 app icon, deterministically, from the design-system palette.
//
// The mark mirrors the app's signature `AttractivenessGauge`: a faint track with a warm amber arc, a small
// dusty-teal indicator dot at the arc's leading end, and a serif "M" monogram at the center — so the icon
// reads as a natural extension of the product. Re-run with `swift scripts/generate_icon.swift`.
import AppKit
import CoreText

// MARK: - Palette (mirrors MeridianDesignSystem/Palette.swift)

func c(_ r: Double, _ g: Double, _ b: Double) -> CGColor {
  CGColor(red: r, green: g, blue: b, alpha: 1)
}

let appBackground = c(0.945, 0.928, 0.878)
let appCard = c(0.996, 0.988, 0.965)
let appWarmTag = c(0.945, 0.776, 0.620)
let appAccent = c(0.910, 0.624, 0.227)
let appTeal = c(0.498, 0.682, 0.659)
let appInk = c(0.110, 0.106, 0.098)

let size: CGFloat = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
guard let ctx = CGContext(
  data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0,
  space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
) else { fatalError("could not create context") }

let rect = CGRect(x: 0, y: 0, width: size, height: size)

// MARK: - Background: soft, light warm gradient (cream paper → very slightly warmer cream)

let warmFoot = c(0.957, 0.918, 0.842) // a touch of warmth, kept light and on-brand
let bg = CGGradient(
  colorsSpace: cs,
  colors: [appCard, appBackground, warmFoot] as CFArray,
  locations: [0.0, 0.55, 1.0]
)!
ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])

// MARK: - The gauge

let center = CGPoint(x: size / 2, y: size / 2)
let radius: CGFloat = 312
let lineWidth: CGFloat = 78

// Faint full-circle track.
ctx.setLineWidth(lineWidth)
ctx.setLineCap(.round)
ctx.setStrokeColor(appInk.copy(alpha: 0.08)!)
ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
ctx.strokePath()

// Amber arc, ~72% of the ring, starting at the top and sweeping clockwise (matches the app gauge).
let fraction = 0.72
let start = CGFloat.pi / 2 // top
let end = start - CGFloat(fraction) * .pi * 2 // clockwise
ctx.setStrokeColor(appAccent)
ctx.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
ctx.strokePath()

/// Dusty-teal indicator dot at the arc's leading (top) end.
let dot = CGPoint(x: center.x + radius * cos(start), y: center.y + radius * sin(start))
ctx.setFillColor(appTeal)
ctx.fillEllipse(in: CGRect(
  x: dot.x - lineWidth * 0.38,
  y: dot.y - lineWidth * 0.38,
  width: lineWidth * 0.76,
  height: lineWidth * 0.76
))

// MARK: - Serif "M" monogram at the center

let glyphSize: CGFloat = 360
let font = NSFont(name: "Georgia-Bold", size: glyphSize)
  ?? NSFont(name: "TimesNewRomanPS-BoldMT", size: glyphSize)
  ?? NSFont.systemFont(ofSize: glyphSize, weight: .bold)
let attrs: [NSAttributedString.Key: Any] = [
  .font: font,
  .foregroundColor: NSColor(cgColor: appInk)!
]
let line = CTLineCreateWithAttributedString(NSAttributedString(string: "M", attributes: attrs))
/// Center the glyph's optical bounding box on the canvas center. `bounds` is expressed relative to the
/// text origin (baseline), so placing the box center at the canvas center means
/// textPosition + bounds.mid == center → textPosition = center - bounds.mid.
let bounds = CTLineGetBoundsWithOptions(line, .useOpticalBounds)
ctx.textPosition = CGPoint(
  x: center.x - bounds.midX,
  y: center.y - bounds.midY
)
CTLineDraw(line, ctx)

// MARK: - Write PNG

guard let image = ctx.makeImage() else { fatalError("could not render image") }
let rep = NSBitmapImageRep(cgImage: image)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("could not encode PNG") }
let out = URL(fileURLWithPath: "Meridian/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png")
try! png.write(to: out)
print("Wrote \(out.path) (\(png.count) bytes)")
