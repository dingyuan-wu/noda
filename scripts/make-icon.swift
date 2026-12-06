import AppKit
import CoreGraphics
import Foundation

// Generates a crisp macOS .iconset for Noda using pure CoreGraphics.
let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources/AppIcon.iconset")
try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

func renderIcon(px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
    let size = CGFloat(px)
    let rect = CGRect(x: 0, y: 0, width: size, height: size)
    let inset = size * 0.08
    let card = rect.insetBy(dx: inset, dy: inset)
    let radius = card.width * 0.225

    // Background squircle with rich indigo-to-violet gradient
    let clipPath = CGPath(roundedRect: card, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.saveGState()
    ctx.addPath(clipPath)
    ctx.clip()

    let cs = CGColorSpaceCreateDeviceRGB()
    let colors = [
        CGColor(srgbRed: 0.14, green: 0.20, blue: 0.48, alpha: 1),
        CGColor(srgbRed: 0.36, green: 0.28, blue: 0.85, alpha: 1),
        CGColor(srgbRed: 0.56, green: 0.34, blue: 0.92, alpha: 1),
    ] as CFArray
    let gradient = CGGradient(colorsSpace: cs, colors: colors, locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(
        gradient,
        start: CGPoint(x: card.minX, y: card.maxY),
        end: CGPoint(x: card.maxX, y: card.minY),
        options: []
    )

    // Subtle dot grid inside icon
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.14))
    let step = card.width / 8
    let dotR = max(size * 0.008, 0.8)
    for ix in 1..<8 {
        for iy in 1..<8 {
            let cx = card.minX + CGFloat(ix) * step
            let cy = card.minY + CGFloat(iy) * step
            ctx.fillEllipse(in: CGRect(x: cx - dotR, y: cy - dotR, width: dotR * 2, height: dotR * 2))
        }
    }

    // Connected node + diamond + curved arrow glyph (symbolizing whiteboard + architecture)
    let lineW = max(size * 0.032, 1.5)
    ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.95))
    ctx.setLineWidth(lineW)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)

    // Top-left rounded box
    let box1 = CGRect(x: card.minX + card.width * 0.16, y: card.minY + card.height * 0.54, width: card.width * 0.28, height: card.height * 0.24)
    let b1Path = CGPath(roundedRect: box1, cornerWidth: size * 0.04, cornerHeight: size * 0.04, transform: nil)
    ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.addPath(b1Path)
    ctx.fillPath()
    ctx.addPath(b1Path)
    ctx.strokePath()

    // Bottom-right diamond
    let dCx = card.minX + card.width * 0.70
    let dCy = card.minY + card.height * 0.34
    let dR = card.width * 0.16
    let dPath = CGMutablePath()
    dPath.move(to: CGPoint(x: dCx, y: dCy + dR))
    dPath.addLine(to: CGPoint(x: dCx + dR, y: dCy))
    dPath.addLine(to: CGPoint(x: dCx, y: dCy - dR))
    dPath.addLine(to: CGPoint(x: dCx - dR, y: dCy))
    dPath.closeSubpath()
    ctx.setFillColor(CGColor(srgbRed: 0.98, green: 0.84, blue: 0.38, alpha: 0.32))
    ctx.addPath(dPath)
    ctx.fillPath()
    ctx.addPath(dPath)
    ctx.strokePath()

    // Curved connector from box1 to diamond
    let startPt = CGPoint(x: box1.maxX + size * 0.01, y: box1.midY)
    let endPt = CGPoint(x: dCx - dR - size * 0.015, y: dCy + dR * 0.15)
    ctx.move(to: startPt)
    ctx.addCurve(
        to: endPt,
        control1: CGPoint(x: startPt.x + card.width * 0.16, y: startPt.y),
        control2: CGPoint(x: endPt.x - card.width * 0.14, y: endPt.y)
    )
    ctx.strokePath()

    // Arrowhead
    let headSize = size * 0.065
    ctx.move(to: CGPoint(x: endPt.x - headSize, y: endPt.y + headSize * 0.55))
    ctx.addLine(to: endPt)
    ctx.addLine(to: CGPoint(x: endPt.x - headSize * 0.75, y: endPt.y - headSize * 0.75))
    ctx.strokePath()

    // Sparkle star top-right
    let sCx = card.minX + card.width * 0.76
    let sCy = card.minY + card.height * 0.74
    let sR = card.width * 0.085
    let star = CGMutablePath()
    star.move(to: CGPoint(x: sCx, y: sCy + sR))
    star.addQuadCurve(to: CGPoint(x: sCx + sR, y: sCy), control: CGPoint(x: sCx + sR * 0.18, y: sCy + sR * 0.18))
    star.addQuadCurve(to: CGPoint(x: sCx, y: sCy - sR), control: CGPoint(x: sCx + sR * 0.18, y: sCy - sR * 0.18))
    star.addQuadCurve(to: CGPoint(x: sCx - sR, y: sCy), control: CGPoint(x: sCx - sR * 0.18, y: sCy - sR * 0.18))
    star.addQuadCurve(to: CGPoint(x: sCx, y: sCy + sR), control: CGPoint(x: sCx - sR * 0.18, y: sCy + sR * 0.18))
    ctx.setFillColor(CGColor(srgbRed: 1, green: 0.94, blue: 0.62, alpha: 0.96))
    ctx.addPath(star)
    ctx.fillPath()

    ctx.restoreGState()
    return rep.representation(using: .png, properties: [:])!
}

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in sizes {
    let data = renderIcon(px: px)
    try data.write(to: outDir.appendingPathComponent(name))
}
print("Generated iconset at \(outDir.path)")
