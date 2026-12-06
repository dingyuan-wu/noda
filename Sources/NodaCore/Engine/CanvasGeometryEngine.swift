import Foundation

public enum ResizeHandle: String, CaseIterable, Sendable {
    case topLeft, top, topRight, right, bottomRight, bottom, bottomLeft, left
}

public enum ConnectorEndpointHandle: String, Sendable {
    case start
    case end
}

public struct AlignmentGuide: Hashable, Sendable {
    public enum Axis: Sendable {
        case horizontal
        case vertical
    }

    public var axis: Axis
    public var position: Double
    public var spanStart: Double
    public var spanEnd: Double

    public init(axis: Axis, position: Double, spanStart: Double, spanEnd: Double) {
        self.axis = axis
        self.position = position
        self.spanStart = spanStart
        self.spanEnd = spanEnd
    }
}

public enum CanvasGeometryEngine {
    /// Resolves connector points including live bindings and orthogonal Draw.io-style elbow routing.
    public static func resolvedConnectorPoints(for element: CanvasElement, in document: BoardDocument) -> [Point2D] {
        guard element.kind.isConnector else { return element.points }
        var start = element.points.first ?? element.frame.origin
        var end = element.points.last ?? Point2D(x: element.frame.maxX, y: element.frame.maxY)

        let sourceElement = element.startBinding.flatMap { document.element(withID: $0.elementID) }
        let targetElement = element.endBinding.flatMap { document.element(withID: $0.elementID) }

        if let src = sourceElement, let binding = element.startBinding {
            let ref = targetElement?.boundingBox.center ?? end
            start = src.anchorPoint(for: binding.anchor, toward: ref)
        }
        if let dst = targetElement, let binding = element.endBinding {
            let ref = sourceElement?.boundingBox.center ?? start
            end = dst.anchorPoint(for: binding.anchor, toward: ref)
        }

        switch element.routing {
        case .straight, .curved:
            if element.points.count > 2 {
                var pts = element.points
                pts[0] = start
                pts[pts.count - 1] = end
                return pts
            }
            return [start, end]
        case .orthogonal:
            return orthogonalWaypoints(from: start, to: end)
        }
    }

    public static func orthogonalWaypoints(from a: Point2D, to b: Point2D) -> [Point2D] {
        let dx = b.x - a.x
        let dy = b.y - a.y
        if abs(dx) < 6 || abs(dy) < 6 {
            return [a, b]
        }
        if abs(dx) >= abs(dy) {
            let midX = (a.x + b.x) / 2
            return [a, Point2D(x: midX, y: a.y), Point2D(x: midX, y: b.y), b]
        } else {
            let midY = (a.y + b.y) / 2
            return [a, Point2D(x: a.x, y: midY), Point2D(x: b.x, y: midY), b]
        }
    }

    public static func hitTest(point: Point2D, in document: BoardDocument, tolerance: Double = 8.0) -> CanvasElement? {
        let hiddenMindMap = MindMapLayoutEngine.hiddenNodeIDs(in: document.elements)
        let ordered = document.sortedElements.reversed()
        var frameCandidate: CanvasElement?

        for element in ordered {
            if hiddenMindMap.contains(element.id) { continue }
            if element.kind == .frame {
                if element.frame.contains(point), frameCandidate == nil {
                    frameCandidate = element
                }
                continue
            }
            if hits(element: element, at: point, in: document, tolerance: tolerance) {
                return element
            }
        }
        return frameCandidate
    }

    public static func hits(
        element: CanvasElement,
        at point: Point2D,
        in document: BoardDocument,
        tolerance: Double = 8.0
    ) -> Bool {
        switch element.kind {
        case .arrow, .line:
            let pts = resolvedConnectorPoints(for: element, in: document)
            return distanceToPolyline(point: point, polyline: pts) <= max(tolerance, element.strokeWidth + 5)
        case .freehand:
            return distanceToPolyline(point: point, polyline: element.points) <= max(tolerance, element.strokeWidth + 6)
        case .diamond:
            let r = element.frame.standardized
            let nx = abs(point.x - r.midX) / max(r.width / 2, 1)
            let ny = abs(point.y - r.midY) / max(r.height / 2, 1)
            return (nx + ny) <= 1.08
        case .ellipse:
            let r = element.frame.standardized
            let nx = (point.x - r.midX) / max(r.width / 2, 1)
            let ny = (point.y - r.midY) / max(r.height / 2, 1)
            return (nx * nx + ny * ny) <= 1.08
        default:
            return element.frame.standardized.insetBy(dx: -tolerance * 0.4, dy: -tolerance * 0.4).contains(point)
        }
    }

    public static func handlePositions(for rect: Rect2D) -> [ResizeHandle: Point2D] {
        let r = rect.standardized
        return [
            .topLeft: Point2D(x: r.minX, y: r.minY),
            .top: Point2D(x: r.midX, y: r.minY),
            .topRight: Point2D(x: r.maxX, y: r.minY),
            .right: Point2D(x: r.maxX, y: r.midY),
            .bottomRight: Point2D(x: r.maxX, y: r.maxY),
            .bottom: Point2D(x: r.midX, y: r.maxY),
            .bottomLeft: Point2D(x: r.minX, y: r.maxY),
            .left: Point2D(x: r.minX, y: r.midY),
        ]
    }

    public static func hitTestResizeHandle(
        point: Point2D,
        selectionRect: Rect2D,
        zoom: Double
    ) -> ResizeHandle? {
        let radius = 8.0 / max(zoom, 0.25)
        for (handle, pos) in handlePositions(for: selectionRect) {
            if point.distance(to: pos) <= radius {
                return handle
            }
        }
        return nil
    }

    public static func hitTestConnectorEndpoint(
        point: Point2D,
        connector: CanvasElement,
        in document: BoardDocument,
        zoom: Double
    ) -> ConnectorEndpointHandle? {
        let pts = resolvedConnectorPoints(for: connector, in: document)
        guard let first = pts.first, let last = pts.last else { return nil }
        let radius = 10.0 / max(zoom, 0.25)
        if point.distance(to: last) <= radius { return .end }
        if point.distance(to: first) <= radius { return .start }
        return nil
    }

    public static func resizedRect(
        initial: Rect2D,
        handle: ResizeHandle,
        delta: Point2D,
        minSize: Double = 24
    ) -> Rect2D {
        var minX = initial.minX
        var maxX = initial.maxX
        var minY = initial.minY
        var maxY = initial.maxY

        switch handle {
        case .topLeft:
            minX = min(initial.minX + delta.x, maxX - minSize)
            minY = min(initial.minY + delta.y, maxY - minSize)
        case .top:
            minY = min(initial.minY + delta.y, maxY - minSize)
        case .topRight:
            maxX = max(initial.maxX + delta.x, minX + minSize)
            minY = min(initial.minY + delta.y, maxY - minSize)
        case .right:
            maxX = max(initial.maxX + delta.x, minX + minSize)
        case .bottomRight:
            maxX = max(initial.maxX + delta.x, minX + minSize)
            maxY = max(initial.maxY + delta.y, minY + minSize)
        case .bottom:
            maxY = max(initial.maxY + delta.y, minY + minSize)
        case .bottomLeft:
            minX = min(initial.minX + delta.x, maxX - minSize)
            maxY = max(initial.maxY + delta.y, minY + minSize)
        case .left:
            minX = min(initial.minX + delta.x, maxX - minSize)
        }
        return Rect2D(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// Computes magnetic alignment guides (like Figma / Draw.io) while dragging elements.
    public static func computeSnap(
        movingBounds: Rect2D,
        staticElements: [CanvasElement],
        threshold: Double = 6.0
    ) -> (dx: Double, dy: Double, guides: [AlignmentGuide]) {
        var bestDX: Double?
        var bestDY: Double?
        var guides: [AlignmentGuide] = []

        let movingXs = [movingBounds.minX, movingBounds.midX, movingBounds.maxX]
        let movingYs = [movingBounds.minY, movingBounds.midY, movingBounds.maxY]

        var matchedXGuide: AlignmentGuide?
        var matchedYGuide: AlignmentGuide?

        for other in staticElements where other.kind.isClosedShape {
            let ob = other.boundingBox
            let targetXs = [ob.minX, ob.midX, ob.maxX]
            let targetYs = [ob.minY, ob.midY, ob.maxY]

            for mx in movingXs {
                for tx in targetXs {
                    let diff = tx - mx
                    if abs(diff) <= threshold, (bestDX == nil || abs(diff) < abs(bestDX!)) {
                        bestDX = diff
                        matchedXGuide = AlignmentGuide(
                            axis: .vertical,
                            position: tx,
                            spanStart: min(movingBounds.minY, ob.minY) - 24,
                            spanEnd: max(movingBounds.maxY, ob.maxY) + 24
                        )
                    }
                }
            }

            for my in movingYs {
                for ty in targetYs {
                    let diff = ty - my
                    if abs(diff) <= threshold, (bestDY == nil || abs(diff) < abs(bestDY!)) {
                        bestDY = diff
                        matchedYGuide = AlignmentGuide(
                            axis: .horizontal,
                            position: ty,
                            spanStart: min(movingBounds.minX, ob.minX) - 24,
                            spanEnd: max(movingBounds.maxX, ob.maxX) + 24
                        )
                    }
                }
            }
        }

        if let gx = matchedXGuide { guides.append(gx) }
        if let gy = matchedYGuide { guides.append(gy) }
        return (bestDX ?? 0, bestDY ?? 0, guides)
    }

    public static func nearestBindableElement(
        to point: Point2D,
        in document: BoardDocument,
        excluding: UUID? = nil,
        margin: Double = 18.0
    ) -> ElementBinding? {
        for el in document.sortedElements.reversed() where el.kind.isClosedShape && el.kind != .frame && el.id != excluding {
            let expanded = el.frame.standardized.insetBy(dx: -margin, dy: -margin)
            if expanded.contains(point) {
                let candidates: [(AnchorSide, Point2D)] = [
                    (.top, el.anchorPoint(for: .top)),
                    (.right, el.anchorPoint(for: .right)),
                    (.bottom, el.anchorPoint(for: .bottom)),
                    (.left, el.anchorPoint(for: .left)),
                ]
                let nearest = candidates.min { $0.1.distance(to: point) < $1.1.distance(to: point) }
                return ElementBinding(elementID: el.id, anchor: nearest?.0 ?? .auto)
            }
        }
        return nil
    }

    public static func rotationHandlePosition(for rect: Rect2D, zoom: Double) -> Point2D {
        let r = rect.standardized
        return Point2D(x: r.midX, y: r.minY - 26.0 / max(zoom, 0.25))
    }

    public static func hitTestRotationHandle(point: Point2D, selectionRect: Rect2D, zoom: Double) -> Bool {
        let handle = rotationHandlePosition(for: selectionRect, zoom: zoom)
        return point.distance(to: handle) <= 10.0 / max(zoom, 0.25)
    }

    /// Hit-tests the 4 interactive connection port dots (Top/Right/Bottom/Left) on a hovered/selected shape.
    public static func hitTestAnchorPort(
        point: Point2D,
        element: CanvasElement,
        zoom: Double
    ) -> AnchorSide? {
        guard element.kind.isClosedShape && element.kind != .frame && element.kind != .table && element.kind != .mindMapNode else {
            return nil
        }
        let radius = 9.0 / max(zoom, 0.25)
        let sides: [AnchorSide] = [.top, .right, .bottom, .left]
        for side in sides {
            let pt = element.anchorPoint(for: side)
            if point.distance(to: pt) <= radius {
                return side
            }
        }
        return nil
    }

    /// Hit-tests the Mind Map collapse/expand `+N` pill or quick-add `+` button right on the canvas.
    public static func mindMapQuickAddPosition(for element: CanvasElement, in elements: [CanvasElement]) -> Point2D {
        let box = element.frame.standardized
        let layout = element.mindMapLayout ?? .balanced
        if layout == .downTree {
            return Point2D(x: box.midX, y: box.maxY + 14)
        }
        if let pid = element.mindMapParentID,
           let parent = elements.first(where: { $0.id == pid }),
           box.midX < parent.frame.midX {
            return Point2D(x: box.minX - 15, y: box.midY)
        }
        return Point2D(x: box.maxX + 15, y: box.midY)
    }

    public static func tableColumnXs(for element: CanvasElement) -> [Double] {
        let table = element.tableData ?? TableData()
        let fracs = table.normalizedColumnFractions
        let box = element.frame.standardized
        var xs: [Double] = [box.minX]
        var acc = box.minX
        for f in fracs {
            acc += box.width * f
            xs.append(acc)
        }
        return xs
    }

    public static func tableCellRect(for element: CanvasElement, row: Int, col: Int) -> Rect2D {
        let table = element.tableData ?? TableData()
        let rows = max(table.rowCount, 1)
        let xs = tableColumnXs(for: element)
        let box = element.frame.standardized
        let cellH = box.height / Double(rows)
        let x0 = xs.indices.contains(col) ? xs[col] : box.minX
        let x1 = xs.indices.contains(col + 1) ? xs[col + 1] : box.maxX
        return Rect2D(
            x: x0,
            y: box.y + Double(row) * cellH,
            width: max(x1 - x0, 12),
            height: cellH
        )
    }

    public static func tableCellAt(point: Point2D, in element: CanvasElement) -> (row: Int, col: Int)? {
        guard element.kind == .table else { return nil }
        let box = element.frame.standardized
        guard box.contains(point) else { return nil }
        let table = element.tableData ?? TableData()
        let rows = max(table.rowCount, 1)
        let row = min(rows - 1, max(0, Int(((point.y - box.y) / max(box.height, 1)) * Double(rows))))
        let xs = tableColumnXs(for: element)
        var matchedCol = max(0, xs.count - 2)
        for c in 0..<max(1, xs.count - 1) {
            if point.x >= xs[c] && point.x <= xs[c + 1] {
                matchedCol = c
                break
            }
        }
        return (row, matchedCol)
    }

    /// Hit-tests internal vertical column divider lines of a selected table for live column width dragging!
    public static func hitTestTableColumnDivider(point: Point2D, tableElement: CanvasElement, zoom: Double) -> Int? {
        guard tableElement.kind == .table else { return nil }
        let box = tableElement.frame.standardized
        guard point.y >= box.minY && point.y <= box.maxY else { return nil }
        let xs = tableColumnXs(for: tableElement)
        let tol = 6.0 / max(zoom, 0.25)
        for i in 1..<(xs.count - 1) {
            if abs(point.x - xs[i]) <= tol {
                return i
            }
        }
        return nil
    }

    public static func tableAddRowButtonRect(for element: CanvasElement, zoom: Double) -> Rect2D {
        let box = element.frame.standardized
        let h = 18.0 / max(zoom, 0.5)
        return Rect2D(x: box.minX + 12, y: box.maxY + 6 / max(zoom, 0.5), width: max(box.width - 24, 40), height: h)
    }

    public static func tableAddColButtonRect(for element: CanvasElement, zoom: Double) -> Rect2D {
        let box = element.frame.standardized
        let w = 18.0 / max(zoom, 0.5)
        return Rect2D(x: box.maxX + 6 / max(zoom, 0.5), y: box.minY + 12, width: w, height: max(box.height - 24, 40))
    }

    private static func distanceToPolyline(point: Point2D, polyline: [Point2D]) -> Double {
        guard polyline.count >= 2 else {
            return polyline.first?.distance(to: point) ?? .greatestFiniteMagnitude
        }
        var minDist = Double.greatestFiniteMagnitude
        for i in 0..<(polyline.count - 1) {
            minDist = min(minDist, distanceToSegment(point: point, a: polyline[i], b: polyline[i + 1]))
        }
        return minDist
    }

    private static func distanceToSegment(point p: Point2D, a: Point2D, b: Point2D) -> Double {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        if lenSq <= 0.0001 { return p.distance(to: a) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        let proj = Point2D(x: a.x + t * dx, y: a.y + t * dy)
        return p.distance(to: proj)
    }
}
