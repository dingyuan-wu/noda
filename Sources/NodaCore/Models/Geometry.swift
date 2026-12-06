import CoreGraphics
import Foundation

public struct Point2D: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double

    public static let zero = Point2D(x: 0, y: 0)

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public init(_ cgPoint: CGPoint) {
        self.x = Double(cgPoint.x)
        self.y = Double(cgPoint.y)
    }

    public var cgPoint: CGPoint {
        CGPoint(x: x, y: y)
    }

    public func distance(to other: Point2D) -> Double {
        hypot(other.x - x, other.y - y)
    }

    public func offsetBy(dx: Double, dy: Double) -> Point2D {
        Point2D(x: x + dx, y: y + dy)
    }

    public static func + (lhs: Point2D, rhs: Point2D) -> Point2D {
        Point2D(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    public static func - (lhs: Point2D, rhs: Point2D) -> Point2D {
        Point2D(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }
}

public struct Size2D: Codable, Hashable, Sendable {
    public var width: Double
    public var height: Double

    public static let zero = Size2D(width: 0, height: 0)

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public init(_ cgSize: CGSize) {
        self.width = Double(cgSize.width)
        self.height = Double(cgSize.height)
    }

    public var cgSize: CGSize {
        CGSize(width: width, height: height)
    }
}

public struct Rect2D: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public static let zero = Rect2D(x: 0, y: 0, width: 0, height: 0)

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(origin: Point2D, size: Size2D) {
        self.x = origin.x
        self.y = origin.y
        self.width = size.width
        self.height = size.height
    }

    public init(_ cgRect: CGRect) {
        self.x = Double(cgRect.origin.x)
        self.y = Double(cgRect.origin.y)
        self.width = Double(cgRect.size.width)
        self.height = Double(cgRect.size.height)
    }

    public init(from a: Point2D, to b: Point2D) {
        self.x = min(a.x, b.x)
        self.y = min(a.y, b.y)
        self.width = abs(b.x - a.x)
        self.height = abs(b.y - a.y)
    }

    public var cgRect: CGRect {
        CGRect(x: x, y: y, width: width, height: height)
    }

    public var minX: Double { x }
    public var maxX: Double { x + width }
    public var minY: Double { y }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }

    public var origin: Point2D {
        get { Point2D(x: x, y: y) }
        set { x = newValue.x; y = newValue.y }
    }

    public var size: Size2D {
        get { Size2D(width: width, height: height) }
        set { width = newValue.width; height = newValue.height }
    }

    public var center: Point2D {
        Point2D(x: midX, y: midY)
    }

    public var standardized: Rect2D {
        Rect2D(
            x: width < 0 ? x + width : x,
            y: height < 0 ? y + height : y,
            width: abs(width),
            height: abs(height)
        )
    }

    public func insetBy(dx: Double, dy: Double) -> Rect2D {
        Rect2D(x: x + dx, y: y + dy, width: width - 2 * dx, height: height - 2 * dy)
    }

    public func contains(_ point: Point2D) -> Bool {
        let r = standardized
        return point.x >= r.minX && point.x <= r.maxX && point.y >= r.minY && point.y <= r.maxY
    }

    public func intersects(_ other: Rect2D) -> Bool {
        let a = standardized
        let b = other.standardized
        return a.minX <= b.maxX && a.maxX >= b.minX && a.minY <= b.maxY && a.maxY >= b.minY
    }

    public func union(_ other: Rect2D) -> Rect2D {
        let a = standardized
        let b = other.standardized
        let minX = min(a.minX, b.minX)
        let minY = min(a.minY, b.minY)
        let maxX = max(a.maxX, b.maxX)
        let maxY = max(a.maxY, b.maxY)
        return Rect2D(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}
