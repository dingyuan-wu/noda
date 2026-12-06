import Foundation

/// Uniform spatial hash grid for fast O(1)/O(k) viewport culling, hit-testing, and marquee selection
/// on large multi-thousand-element boards.
public struct SpatialGridIndex: Sendable {
    private struct CellKey: Hashable, Sendable {
        let cx: Int
        let cy: Int
    }

    public let cellSize: Double
    private var buckets: [CellKey: [UUID]] = [:]
    private var boundsByID: [UUID: Rect2D] = [:]

    public init(cellSize: Double = 256.0) {
        self.cellSize = max(cellSize, 32.0)
    }

    public init(elements: [CanvasElement], cellSize: Double = 256.0) {
        self.cellSize = max(cellSize, 32.0)
        rebuild(from: elements)
    }

    public var count: Int { boundsByID.count }

    public mutating func rebuild(from elements: [CanvasElement]) {
        buckets.removeAll(keepingCapacity: true)
        boundsByID.removeAll(keepingCapacity: true)
        for el in elements {
            insert(id: el.id, bounds: el.boundingBox)
        }
    }

    public mutating func insert(id: UUID, bounds: Rect2D) {
        let r = bounds.standardized
        boundsByID[id] = r
        for key in cellKeys(for: r) {
            buckets[key, default: []].append(id)
        }
    }

    public func query(rect: Rect2D) -> Set<UUID> {
        let r = rect.standardized
        var candidates = Set<UUID>()
        for key in cellKeys(for: r) {
            if let ids = buckets[key] {
                for id in ids {
                    if let b = boundsByID[id], b.intersects(r) {
                        candidates.insert(id)
                    }
                }
            }
        }
        return candidates
    }

    public func query(point: Point2D, radius: Double = 10.0) -> Set<UUID> {
        let rect = Rect2D(x: point.x - radius, y: point.y - radius, width: radius * 2, height: radius * 2)
        return query(rect: rect)
    }

    private func cellKeys(for rect: Rect2D) -> [CellKey] {
        let minCX = Int(floor(rect.minX / cellSize))
        let maxCX = Int(floor(rect.maxX / cellSize))
        let minCY = Int(floor(rect.minY / cellSize))
        let maxCY = Int(floor(rect.maxY / cellSize))
        // Guard against pathological giant coordinates
        guard (maxCX - minCX) < 200 && (maxCY - minCY) < 200 else {
            return [CellKey(cx: minCX, cy: minCY)]
        }
        var keys: [CellKey] = []
        keys.reserveCapacity((maxCX - minCX + 1) * (maxCY - minCY + 1))
        for cx in minCX...maxCX {
            for cy in minCY...maxCY {
                keys.append(CellKey(cx: cx, cy: cy))
            }
        }
        return keys
    }
}
