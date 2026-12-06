import CoreGraphics
import Foundation

/// Deterministic PRNG so hand-drawn shapes never flicker while panning, zooming, or dragging.
public struct SeededGenerator: Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        self.state = seed == 0 ? 0x9E37_79B9_7F4A_7C15 : seed
    }

    public mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Returns a value in `[-1, 1]`.
    public mutating func nextSignedUnit() -> Double {
        let unit = Double(nextUInt64() & 0x001F_FFFF_FFFF_FFFF) / Double(0x001F_FFFF_FFFF_FFFF)
        return unit * 2.0 - 1.0
    }
}

/// Pure-Swift Rough.js-inspired procedural path generator supporting both
/// Excalidraw-style hand-drawn wobble and Draw.io-style crisp architectural vectors.
public enum RoughEngine {
    public static func effectiveRoughness(for element: CanvasElement, documentStyle: RenderStyle) -> Double {
        switch documentStyle {
        case .architectural:
            return 0.0
        case .sketchy:
            return max(0.0, element.roughness)
        }
    }

    public static func linePath(
        from a: Point2D,
        to b: Point2D,
        roughness: Double,
        seed: UInt64,
        doubleStroke: Bool = true
    ) -> CGPath {
        let path = CGMutablePath()
        guard roughness > 0.05 else {
            path.move(to: a.cgPoint)
            path.addLine(to: b.cgPoint)
            return path
        }

        var rng = SeededGenerator(seed: seed)
        appendRoughSegment(to: path, from: a, to: b, roughness: roughness, rng: &rng, overlay: false)
        if doubleStroke {
            appendRoughSegment(to: path, from: a, to: b, roughness: roughness * 0.85, rng: &rng, overlay: true)
        }
        return path
    }

    public static func shapeStrokePath(for element: CanvasElement, documentStyle: RenderStyle) -> CGPath {
        let r = effectiveRoughness(for: element, documentStyle: documentStyle)
        let box = element.frame.standardized

        switch element.kind {
        case .rectangle, .stickyNote:
            return rectanglePath(rect: box, cornerRadius: element.kind == .stickyNote ? 4 : 0, roughness: r, seed: element.seed)
        case .roundedRectangle, .frame, .mindMapNode, .table:
            let radius = min(element.cornerRadius, min(box.width, box.height) * 0.45)
            return rectanglePath(rect: box, cornerRadius: max(radius, 8), roughness: r, seed: element.seed)
        case .ellipse:
            return ellipsePath(rect: box, roughness: r, seed: element.seed)
        case .diamond:
            return diamondPath(rect: box, roughness: r, seed: element.seed)
        case .database:
            return databasePath(rect: box, roughness: r, seed: element.seed)
        case .freehand:
            return smoothFreehandPath(points: element.points)
        case .arrow, .line, .text, .image:
            return CGMutablePath()
        }
    }

    public static func shapeFillClipPath(for element: CanvasElement) -> CGPath {
        let box = element.frame.standardized
        switch element.kind {
        case .rectangle, .stickyNote:
            return CGPath(roundedRect: box.cgRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
        case .roundedRectangle, .frame, .mindMapNode, .table:
            let radius = max(min(element.cornerRadius, min(box.width, box.height) * 0.45), 8)
            return CGPath(roundedRect: box.cgRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        case .ellipse:
            return CGPath(ellipseIn: box.cgRect, transform: nil)
        case .diamond:
            let p = CGMutablePath()
            p.move(to: CGPoint(x: box.midX, y: box.minY))
            p.addLine(to: CGPoint(x: box.maxX, y: box.midY))
            p.addLine(to: CGPoint(x: box.midX, y: box.maxY))
            p.addLine(to: CGPoint(x: box.minX, y: box.midY))
            p.closeSubpath()
            return p
        case .database:
            let ry = min(box.height * 0.16, 18.0)
            let p = CGMutablePath()
            p.addRoundedRect(in: box.cgRect, cornerWidth: box.width * 0.12, cornerHeight: ry)
            return p
        default:
            return CGPath(rect: box.cgRect, transform: nil)
        }
    }

    public static func hachureFillPath(
        in rect: Rect2D,
        crossHatch: Bool,
        roughness: Double,
        seed: UInt64,
        gap: Double = 8.5
    ) -> CGPath {
        let path = CGMutablePath()
        var rng = SeededGenerator(seed: seed ^ 0xA5A5_5A5A_1234_5678)
        let diag = hypot(rect.width, rect.height)
        let step = max(gap, 5.0)
        var offset = -diag

        while offset <= diag {
            let p1 = Point2D(x: rect.minX + offset, y: rect.minY - 8)
            let p2 = Point2D(x: rect.minX + offset + rect.height, y: rect.maxY + 8)
            if roughness > 0.05 {
                appendRoughSegment(to: path, from: p1, to: p2, roughness: roughness * 0.65, rng: &rng, overlay: false)
            } else {
                path.move(to: p1.cgPoint)
                path.addLine(to: p2.cgPoint)
            }
            offset += step
        }

        if crossHatch {
            offset = -diag
            while offset <= diag {
                let p1 = Point2D(x: rect.minX + offset, y: rect.maxY + 8)
                let p2 = Point2D(x: rect.minX + offset + rect.height, y: rect.minY - 8)
                if roughness > 0.05 {
                    appendRoughSegment(to: path, from: p1, to: p2, roughness: roughness * 0.65, rng: &rng, overlay: false)
                } else {
                    path.move(to: p1.cgPoint)
                    path.addLine(to: p2.cgPoint)
                }
                offset += step * 1.15
            }
        }
        return path
    }

    public static func connectorPath(
        points: [Point2D],
        routing: ConnectorRouting,
        roughness: Double,
        seed: UInt64
    ) -> (path: CGPath, startAngle: Double, endAngle: Double) {
        guard points.count >= 2 else {
            return (CGMutablePath(), 0, 0)
        }

        let path = CGMutablePath()
        let first = points[0]
        let last = points[points.count - 1]

        if routing == .curved && points.count == 2 {
            let dx = last.x - first.x
            let dy = last.y - first.y
            let ctrl1: Point2D
            let ctrl2: Point2D
            if abs(dx) >= abs(dy) {
                let offset = max(abs(dx) * 0.42, 28) * (dx >= 0 ? 1 : -1)
                ctrl1 = Point2D(x: first.x + offset, y: first.y)
                ctrl2 = Point2D(x: last.x - offset, y: last.y)
            } else {
                let offset = max(abs(dy) * 0.42, 28) * (dy >= 0 ? 1 : -1)
                ctrl1 = Point2D(x: first.x, y: first.y + offset)
                ctrl2 = Point2D(x: last.x, y: last.y - offset)
            }

            if roughness > 0.05 {
                var rng = SeededGenerator(seed: seed)
                for pass in 0..<2 {
                    let jitter = roughness * (pass == 0 ? 1.8 : 1.3)
                    let c1 = ctrl1.offsetBy(dx: rng.nextSignedUnit() * jitter * 2, dy: rng.nextSignedUnit() * jitter * 2)
                    let c2 = ctrl2.offsetBy(dx: rng.nextSignedUnit() * jitter * 2, dy: rng.nextSignedUnit() * jitter * 2)
                    let s = first.offsetBy(dx: rng.nextSignedUnit() * jitter * 0.5, dy: rng.nextSignedUnit() * jitter * 0.5)
                    let e = last.offsetBy(dx: rng.nextSignedUnit() * jitter * 0.5, dy: rng.nextSignedUnit() * jitter * 0.5)
                    path.move(to: s.cgPoint)
                    path.addCurve(to: e.cgPoint, control1: c1.cgPoint, control2: c2.cgPoint)
                }
            } else {
                path.move(to: first.cgPoint)
                path.addCurve(to: last.cgPoint, control1: ctrl1.cgPoint, control2: ctrl2.cgPoint)
            }

            let startAngle = atan2(ctrl1.y - first.y, ctrl1.x - first.x)
            let endAngle = atan2(last.y - ctrl2.y, last.x - ctrl2.x)
            return (path, startAngle, endAngle)
        }

        var rng = SeededGenerator(seed: seed)
        if roughness > 0.05 {
            for i in 0..<(points.count - 1) {
                appendRoughSegment(to: path, from: points[i], to: points[i + 1], roughness: roughness, rng: &rng, overlay: false)
                appendRoughSegment(to: path, from: points[i], to: points[i + 1], roughness: roughness * 0.8, rng: &rng, overlay: true)
            }
        } else {
            path.move(to: points[0].cgPoint)
            for pt in points.dropFirst() {
                path.addLine(to: pt.cgPoint)
            }
        }

        let startAngle = atan2(points[1].y - points[0].y, points[1].x - points[0].x)
        let prev = points[points.count - 2]
        let endAngle = atan2(last.y - prev.y, last.x - prev.x)
        return (path, startAngle, endAngle)
    }

    public static func arrowHeadPath(
        at tip: Point2D,
        angle: Double,
        style: ArrowHeadStyle,
        size: Double = 13.0
    ) -> (path: CGPath, filled: Bool) {
        let p = CGMutablePath()
        switch style {
        case .none:
            return (p, false)
        case .openArrow:
            let spread = Double.pi / 6.2
            let left = Point2D(x: tip.x - size * cos(angle - spread), y: tip.y - size * sin(angle - spread))
            let right = Point2D(x: tip.x - size * cos(angle + spread), y: tip.y - size * sin(angle + spread))
            p.move(to: left.cgPoint)
            p.addLine(to: tip.cgPoint)
            p.addLine(to: right.cgPoint)
            return (p, false)
        case .filledTriangle:
            let spread = Double.pi / 6.5
            let left = Point2D(x: tip.x - size * cos(angle - spread), y: tip.y - size * sin(angle - spread))
            let right = Point2D(x: tip.x - size * cos(angle + spread), y: tip.y - size * sin(angle + spread))
            p.move(to: tip.cgPoint)
            p.addLine(to: left.cgPoint)
            p.addLine(to: right.cgPoint)
            p.closeSubpath()
            return (p, true)
        case .dot:
            let r = size * 0.34
            p.addEllipse(in: CGRect(x: tip.x - r, y: tip.y - r, width: r * 2, height: r * 2))
            return (p, true)
        }
    }

    public static func smoothFreehandPath(points: [Point2D]) -> CGPath {
        let path = CGMutablePath()
        guard let first = points.first else { return path }
        if points.count == 1 {
            path.addEllipse(in: CGRect(x: first.x - 1, y: first.y - 1, width: 2, height: 2))
            return path
        }
        path.move(to: first.cgPoint)
        if points.count == 2 {
            path.addLine(to: points[1].cgPoint)
            return path
        }
        for i in 1..<(points.count - 1) {
            let current = points[i]
            let next = points[i + 1]
            let mid = CGPoint(x: (current.x + next.x) / 2, y: (current.y + next.y) / 2)
            path.addQuadCurve(to: mid, control: current.cgPoint)
        }
        if let last = points.last {
            path.addLine(to: last.cgPoint)
        }
        return path
    }

    // MARK: - Private Shape Primitives

    private static func rectanglePath(rect: Rect2D, cornerRadius: Double, roughness: Double, seed: UInt64) -> CGPath {
        if roughness <= 0.05 {
            return CGPath(roundedRect: rect.cgRect, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil)
        }

        let path = CGMutablePath()
        var rng = SeededGenerator(seed: seed)

        if cornerRadius > 1 {
            let r = min(cornerRadius, min(rect.width, rect.height) * 0.45)
            for pass in 0..<2 {
                let k = roughness * (pass == 0 ? 1.0 : 0.75)
                let jitter: () -> Double = { rng.nextSignedUnit() * 1.4 * k }
                let tl1 = Point2D(x: rect.minX + r + jitter(), y: rect.minY + jitter())
                let tr0 = Point2D(x: rect.maxX - r + jitter(), y: rect.minY + jitter())
                let tr1 = Point2D(x: rect.maxX + jitter(), y: rect.minY + r + jitter())
                let br0 = Point2D(x: rect.maxX + jitter(), y: rect.maxY - r + jitter())
                let br1 = Point2D(x: rect.maxX - r + jitter(), y: rect.maxY + jitter())
                let bl0 = Point2D(x: rect.minX + r + jitter(), y: rect.maxY + jitter())
                let bl1 = Point2D(x: rect.minX + jitter(), y: rect.maxY - r + jitter())
                let tl0 = Point2D(x: rect.minX + jitter(), y: rect.minY + r + jitter())

                path.move(to: tl1.cgPoint)
                addBowedLine(to: path, from: tl1, to: tr0, roughness: k, rng: &rng)
                path.addQuadCurve(to: tr1.cgPoint, control: CGPoint(x: rect.maxX + jitter(), y: rect.minY + jitter()))
                addBowedLine(to: path, from: tr1, to: br0, roughness: k, rng: &rng)
                path.addQuadCurve(to: br1.cgPoint, control: CGPoint(x: rect.maxX + jitter(), y: rect.maxY + jitter()))
                addBowedLine(to: path, from: br1, to: bl0, roughness: k, rng: &rng)
                path.addQuadCurve(to: bl1.cgPoint, control: CGPoint(x: rect.minX + jitter(), y: rect.maxY + jitter()))
                addBowedLine(to: path, from: bl1, to: tl0, roughness: k, rng: &rng)
                path.addQuadCurve(to: tl1.cgPoint, control: CGPoint(x: rect.minX + jitter(), y: rect.minY + jitter()))
            }
            return path
        }

        let corners = [
            Point2D(x: rect.minX, y: rect.minY),
            Point2D(x: rect.maxX, y: rect.minY),
            Point2D(x: rect.maxX, y: rect.maxY),
            Point2D(x: rect.minX, y: rect.maxY),
        ]
        for i in 0..<4 {
            let a = corners[i]
            let b = corners[(i + 1) % 4]
            appendRoughSegment(to: path, from: a, to: b, roughness: roughness, rng: &rng, overlay: false)
            appendRoughSegment(to: path, from: a, to: b, roughness: roughness * 0.85, rng: &rng, overlay: true)
        }
        return path
    }

    private static func diamondPath(rect: Rect2D, roughness: Double, seed: UInt64) -> CGPath {
        let vertices = [
            Point2D(x: rect.midX, y: rect.minY),
            Point2D(x: rect.maxX, y: rect.midY),
            Point2D(x: rect.midX, y: rect.maxY),
            Point2D(x: rect.minX, y: rect.midY),
        ]
        let path = CGMutablePath()
        if roughness <= 0.05 {
            path.move(to: vertices[0].cgPoint)
            for v in vertices.dropFirst() { path.addLine(to: v.cgPoint) }
            path.closeSubpath()
            return path
        }
        var rng = SeededGenerator(seed: seed)
        for i in 0..<4 {
            let a = vertices[i]
            let b = vertices[(i + 1) % 4]
            appendRoughSegment(to: path, from: a, to: b, roughness: roughness, rng: &rng, overlay: false)
            appendRoughSegment(to: path, from: a, to: b, roughness: roughness * 0.85, rng: &rng, overlay: true)
        }
        return path
    }

    private static func ellipsePath(rect: Rect2D, roughness: Double, seed: UInt64) -> CGPath {
        if roughness <= 0.05 {
            return CGPath(ellipseIn: rect.cgRect, transform: nil)
        }
        let path = CGMutablePath()
        var rng = SeededGenerator(seed: seed)
        let rx = max(rect.width / 2, 1)
        let ry = max(rect.height / 2, 1)
        let cx = rect.midX
        let cy = rect.midY
        let steps = 24

        for pass in 0..<2 {
            let amp = roughness * (pass == 0 ? 2.1 : 1.5)
            let startAngle = rng.nextSignedUnit() * 0.15
            var pts: [CGPoint] = []
            for i in 0...(steps + 1) {
                let theta = startAngle + (Double(i) / Double(steps)) * (.pi * 2.0)
                let rxJ = rx + rng.nextSignedUnit() * amp
                let ryJ = ry + rng.nextSignedUnit() * amp
                pts.append(CGPoint(x: cx + cos(theta) * rxJ, y: cy + sin(theta) * ryJ))
            }
            if let first = pts.first {
                path.move(to: first)
                for i in 1..<(pts.count - 1) {
                    let mid = CGPoint(x: (pts[i].x + pts[i + 1].x) / 2, y: (pts[i].y + pts[i + 1].y) / 2)
                    path.addQuadCurve(to: mid, control: pts[i])
                }
            }
        }
        return path
    }

    private static func databasePath(rect: Rect2D, roughness: Double, seed: UInt64) -> CGPath {
        let ry = min(rect.height * 0.16, 18.0)
        let topRect = Rect2D(x: rect.minX, y: rect.minY, width: rect.width, height: ry * 2)
        let path = CGMutablePath()

        path.addPath(ellipsePath(rect: topRect, roughness: roughness, seed: seed))

        let leftTop = Point2D(x: rect.minX, y: rect.minY + ry)
        let leftBot = Point2D(x: rect.minX, y: rect.maxY - ry)
        let rightTop = Point2D(x: rect.maxX, y: rect.minY + ry)
        let rightBot = Point2D(x: rect.maxX, y: rect.maxY - ry)

        if roughness <= 0.05 {
            path.move(to: leftTop.cgPoint)
            path.addLine(to: leftBot.cgPoint)
            path.move(to: rightTop.cgPoint)
            path.addLine(to: rightBot.cgPoint)
            path.move(to: leftBot.cgPoint)
            path.addCurve(
                to: rightBot.cgPoint,
                control1: CGPoint(x: rect.minX, y: rect.maxY + ry * 0.45),
                control2: CGPoint(x: rect.maxX, y: rect.maxY + ry * 0.45)
            )
        } else {
            var rng = SeededGenerator(seed: seed ^ 0x3333_7777)
            appendRoughSegment(to: path, from: leftTop, to: leftBot, roughness: roughness, rng: &rng, overlay: false)
            appendRoughSegment(to: path, from: rightTop, to: rightBot, roughness: roughness, rng: &rng, overlay: false)
            for pass in 0..<2 {
                let k = roughness * (pass == 0 ? 1.5 : 1.0)
                path.move(to: leftBot.offsetBy(dx: rng.nextSignedUnit() * k, dy: rng.nextSignedUnit() * k).cgPoint)
                path.addCurve(
                    to: rightBot.offsetBy(dx: rng.nextSignedUnit() * k, dy: rng.nextSignedUnit() * k).cgPoint,
                    control1: CGPoint(x: rect.minX + rng.nextSignedUnit() * k, y: rect.maxY + ry * 0.45 + rng.nextSignedUnit() * k),
                    control2: CGPoint(x: rect.maxX + rng.nextSignedUnit() * k, y: rect.maxY + ry * 0.45 + rng.nextSignedUnit() * k)
                )
            }
        }
        return path
    }

    private static func addBowedLine(
        to path: CGMutablePath,
        from a: Point2D,
        to b: Point2D,
        roughness: Double,
        rng: inout SeededGenerator
    ) {
        let len = a.distance(to: b)
        let maxOffset = min(roughness * 1.4, len / 18.0)
        let mid = Point2D(
            x: (a.x + b.x) / 2 + rng.nextSignedUnit() * maxOffset,
            y: (a.y + b.y) / 2 + rng.nextSignedUnit() * maxOffset
        )
        path.addQuadCurve(to: b.cgPoint, control: mid.cgPoint)
    }

    private static func appendRoughSegment(
        to path: CGMutablePath,
        from a: Point2D,
        to b: Point2D,
        roughness: Double,
        rng: inout SeededGenerator,
        overlay: Bool
    ) {
        let len = a.distance(to: b)
        guard len > 0.5 else { return }

        var maxOffset = roughness * 1.65
        if len < 200 {
            maxOffset *= max(len / 200.0, 0.35)
        } else if len > 500 {
            maxOffset *= 1.35
        }
        let diverge = overlay ? maxOffset * 0.65 : maxOffset

        let start = Point2D(
            x: a.x + rng.nextSignedUnit() * diverge * 0.65,
            y: a.y + rng.nextSignedUnit() * diverge * 0.65
        )
        let end = Point2D(
            x: b.x + rng.nextSignedUnit() * diverge * 0.65,
            y: b.y + rng.nextSignedUnit() * diverge * 0.65
        )

        let bow = (rng.nextSignedUnit() * 0.9) * maxOffset * (len / 220.0)
        let dx = b.x - a.x
        let dy = b.y - a.y
        let nx = -dy / len
        let ny = dx / len

        let ctrl1 = Point2D(
            x: a.x + dx * 0.33 + nx * bow + rng.nextSignedUnit() * diverge,
            y: a.y + dy * 0.33 + ny * bow + rng.nextSignedUnit() * diverge
        )
        let ctrl2 = Point2D(
            x: a.x + dx * 0.67 + nx * bow * 0.8 + rng.nextSignedUnit() * diverge,
            y: a.y + dy * 0.67 + ny * bow * 0.8 + rng.nextSignedUnit() * diverge
        )

        path.move(to: start.cgPoint)
        path.addCurve(to: end.cgPoint, control1: ctrl1.cgPoint, control2: ctrl2.cgPoint)
    }
}
