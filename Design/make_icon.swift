// Renders the PitchTracker app icon (1024x1024 PNG).
// Usage: swift Design/make_icon.swift <output.png>
import AppKit
import CoreGraphics

let size = 1024
let S = CGFloat(size)
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"

let cs = CGColorSpaceCreateDeviceRGB()
let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// Use top-left origin, y down.
ctx.translateBy(x: 0, y: S)
ctx.scaleBy(x: 1, y: -1)

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

// Background: night-game turf green, lit from above.
let bg = CGGradient(colorsSpace: cs, colors: [rgb(0x1F7A4D), rgb(0x0B3D27), rgb(0x062517)] as CFArray,
                    locations: [0, 0.6, 1])!
ctx.drawRadialGradient(bg, startCenter: CGPoint(x: S / 2, y: S * 0.32), startRadius: 0,
                       endCenter: CGPoint(x: S / 2, y: S * 0.5), endRadius: S * 0.75,
                       options: [.drawsAfterEndLocation])

// Strike zone: 3x3 grid, kept inside the watch's circular mask.
let zone = CGRect(x: 302, y: 196, width: 420, height: 520)
let cellW = zone.width / 3, cellH = zone.height / 3

// Soft fill so the zone reads as a panel.
ctx.setFillColor(rgb(0xFFFFFF, 0.07))
ctx.fill(zone)

// Inner grid lines.
ctx.setStrokeColor(rgb(0xFFFFFF, 0.45))
ctx.setLineWidth(9)
for i in 1...2 {
    let x = zone.minX + cellW * CGFloat(i)
    ctx.move(to: CGPoint(x: x, y: zone.minY)); ctx.addLine(to: CGPoint(x: x, y: zone.maxY))
    let y = zone.minY + cellH * CGFloat(i)
    ctx.move(to: CGPoint(x: zone.minX, y: y)); ctx.addLine(to: CGPoint(x: zone.maxX, y: y))
}
ctx.strokePath()

// Outer border.
ctx.setStrokeColor(rgb(0xFFFFFF))
ctx.setLineWidth(22)
ctx.setLineJoin(.round)
ctx.stroke(zone)

// Home plate under the zone.
let plateW: CGFloat = 300, plateTop: CGFloat = 776
let px = S / 2 - plateW / 2
ctx.setFillColor(rgb(0xFFFFFF, 0.92))
ctx.move(to: CGPoint(x: px, y: plateTop))
ctx.addLine(to: CGPoint(x: px + plateW, y: plateTop))
ctx.addLine(to: CGPoint(x: px + plateW, y: plateTop + 34))
ctx.addLine(to: CGPoint(x: S / 2, y: plateTop + 96))
ctx.addLine(to: CGPoint(x: px, y: plateTop + 34))
ctx.closePath()
ctx.fillPath()

// Baseball painting the low-and-away corner, straddling the border.
let c = CGPoint(x: zone.maxX - 18, y: zone.maxY - 30)
let r: CGFloat = 118

// Drop shadow.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 14), blur: 30, color: rgb(0x000000, 0.45))
ctx.setFillColor(rgb(0xFFFFFF))
ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
ctx.restoreGState()

// Subtle shading on the ball.
ctx.saveGState()
ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
ctx.clip()
let ballShade = CGGradient(colorsSpace: cs, colors: [rgb(0xFFFFFF), rgb(0xE4E1D8)] as CFArray,
                           locations: [0.55, 1])!
ctx.drawRadialGradient(ballShade, startCenter: CGPoint(x: c.x - r * 0.3, y: c.y - r * 0.35),
                       startRadius: 0, endCenter: c, endRadius: r * 1.05,
                       options: [.drawsAfterEndLocation])

// Seams: two arcs bowing toward the center, with stitches.
let seamColor = rgb(0xD62828)
for side in [-1.0, 1.0] as [CGFloat] {
    // Circle whose arc forms the seam, centered outside the ball.
    let sc = CGPoint(x: c.x + side * r * 1.32, y: c.y)
    let sr = r * 0.98
    let a0: CGFloat = side < 0 ? -0.62 : .pi - 0.62
    let a1: CGFloat = side < 0 ? 0.62 : .pi + 0.62
    ctx.setStrokeColor(seamColor)
    ctx.setLineWidth(9)
    ctx.setLineCap(.round)
    ctx.addArc(center: sc, radius: sr, startAngle: a0, endAngle: a1, clockwise: false)
    ctx.strokePath()

    // Stitches: short ticks across the seam.
    ctx.setLineWidth(7)
    let n = 7
    for i in 0..<n {
        let t = a0 + (a1 - a0) * (CGFloat(i) + 0.5) / CGFloat(n)
        let p = CGPoint(x: sc.x + sr * cos(t), y: sc.y + sr * sin(t))
        let nx = cos(t), ny = sin(t)          // normal
        let tx = -sin(t), ty = cos(t)         // tangent
        let L: CGFloat = 20
        // Angled "V" stitches.
        ctx.move(to: CGPoint(x: p.x - nx * L * 0.5 - tx * 6, y: p.y - ny * L * 0.5 - ty * 6))
        ctx.addLine(to: CGPoint(x: p.x + nx * L * 0.5 + tx * 6, y: p.y + ny * L * 0.5 + ty * 6))
    }
    ctx.strokePath()
}
ctx.restoreGState()

let img = ctx.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
