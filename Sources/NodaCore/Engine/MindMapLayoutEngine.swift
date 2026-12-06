import Foundation

/// Deterministic tree auto-layout engine for Mind Maps (balanced, right-tree, and top-down org chart).
public enum MindMapLayoutEngine {
    public static let branchPalette: [(stroke: CanvasColor, fill: CanvasColor)] = [
        (.indigo, .fillBlue),
        (.teal, .fillTeal),
        (.green, .fillGreen),
        (.amber, .fillYellow),
        (.orange, .fillOrange),
        (.purple, .fillPurple),
        (.pink, .fillRed),
    ]

    public static func createStarterMindMap(
        at rootCenter: Point2D,
        rootTitle: String = "核心主题",
        branches: [String] = ["核心目标", "技术方案", "落地计划"],
        layoutStyle: MindMapLayoutStyle = .balanced,
        renderStyle: RenderStyle = .sketchy,
        baseZIndex: Int = 1
    ) -> [CanvasElement] {
        var root = CanvasElement(
            kind: .mindMapNode,
            frame: Rect2D(x: rootCenter.x - 86, y: rootCenter.y - 28, width: 172, height: 56),
            text: rootTitle,
            fontSize: 18,
            strokeColor: .indigo,
            fillColor: .fillBlue,
            fillStyle: renderStyle == .architectural ? .solid : .hachure,
            strokeWidth: 2.5,
            roughness: renderStyle == .architectural ? 0 : 0.85,
            cornerRadius: 24,
            zIndex: baseZIndex,
            tags: ["mindmap", "root"],
            mindMapParentID: nil,
            mindMapLevel: 0,
            mindMapLayout: layoutStyle
        )

        var nodes: [CanvasElement] = [root]
        var z = baseZIndex + 1
        for (idx, title) in branches.enumerated() {
            let pair = branchPalette[idx % branchPalette.count]
            let child = CanvasElement(
                kind: .mindMapNode,
                frame: Rect2D(x: rootCenter.x + 220, y: rootCenter.y, width: 140, height: 44),
                text: title,
                fontSize: 15,
                strokeColor: pair.stroke,
                fillColor: pair.fill,
                fillStyle: renderStyle == .architectural ? .solid : .hachure,
                strokeWidth: 2.0,
                roughness: renderStyle == .architectural ? 0 : 0.85,
                cornerRadius: 14,
                zIndex: z,
                tags: ["mindmap"],
                mindMapParentID: root.id,
                mindMapLevel: 1,
                mindMapLayout: layoutStyle
            )
            nodes.append(child)
            z += 1
        }
        root = nodes[0]
        layoutTree(rootID: root.id, in: &nodes)
        return nodes
    }

    public static func rootID(for nodeID: UUID, in elements: [CanvasElement]) -> UUID {
        let byID = Dictionary(uniqueKeysWithValues: elements.map { ($0.id, $0) })
        var current = nodeID
        var guardSet = Set<UUID>()
        while let parent = byID[current]?.mindMapParentID, !guardSet.contains(parent), byID[parent] != nil {
            guardSet.insert(current)
            current = parent
        }
        return current
    }

    public static func descendantIDs(of nodeID: UUID, in elements: [CanvasElement], includeSelf: Bool = false) -> Set<UUID> {
        var childrenMap: [UUID: [UUID]] = [:]
        for el in elements where el.kind == .mindMapNode {
            if let pid = el.mindMapParentID {
                childrenMap[pid, default: []].append(el.id)
            }
        }
        var visited = Set<UUID>()
        var stack = childrenMap[nodeID] ?? []
        if includeSelf { visited.insert(nodeID) }
        while let id = stack.popLast() {
            if visited.insert(id).inserted {
                stack.append(contentsOf: childrenMap[id] ?? [])
            }
        }
        return visited
    }

    /// Returns set of node IDs hidden because an ancestor has `isMindMapCollapsed == true`.
    public static func hiddenNodeIDs(in elements: [CanvasElement]) -> Set<UUID> {
        var hidden = Set<UUID>()
        for el in elements where el.kind == .mindMapNode && el.isMindMapCollapsed {
            hidden.formUnion(descendantIDs(of: el.id, in: elements, includeSelf: false))
        }
        return hidden
    }

    public static func visibleChildren(of parentID: UUID, in elements: [CanvasElement]) -> [CanvasElement] {
        guard let parent = elements.first(where: { $0.id == parentID }), !parent.isMindMapCollapsed else {
            return []
        }
        return elements
            .filter { $0.kind == .mindMapNode && $0.mindMapParentID == parentID }
            .sorted { $0.zIndex < $1.zIndex }
    }

    public static func recommendedSize(for text: String, level: Int) -> Size2D {
        let lines = text.isEmpty ? ["节点"] : text.components(separatedBy: "\n")
        let maxChars = lines.map { line -> Double in
            line.reduce(0.0) { acc, ch in acc + (ch.isASCII ? 0.62 : 1.15) }
        }.max() ?? 4.0
        let fontSize: Double = level == 0 ? 18 : (level == 1 ? 15 : 13.5)
        let w = max(level == 0 ? 156 : 112, min(260, maxChars * fontSize + 42))
        let h = (level == 0 ? 52.0 : (level == 1 ? 42.0 : 36.0)) + Double(max(0, lines.count - 1)) * (fontSize * 1.35)
        return Size2D(width: w, height: h)
    }

    /// Recomputes clean non-overlapping positions for an entire mind map tree anchored at its root center.
    public static func layoutTree(rootID: UUID, in elements: inout [CanvasElement]) {
        guard let rootIdx = elements.firstIndex(where: { $0.id == rootID }) else { return }
        let layoutStyle = elements[rootIdx].mindMapLayout ?? .balanced
        let rootCenter = elements[rootIdx].frame.center

        // Update auto sizes preserving root center
        let rootSize = recommendedSize(for: elements[rootIdx].text, level: 0)
        elements[rootIdx].frame = Rect2D(
            x: rootCenter.x - rootSize.width / 2,
            y: rootCenter.y - rootSize.height / 2,
            width: rootSize.width,
            height: rootSize.height
        )
        elements[rootIdx].mindMapLevel = 0

        // Build adjacency map
        var childrenMap: [UUID: [UUID]] = [:]
        var indexByID: [UUID: Int] = [:]
        for (i, el) in elements.enumerated() where el.kind == .mindMapNode {
            indexByID[el.id] = i
            if let pid = el.mindMapParentID {
                childrenMap[pid, default: []].append(el.id)
            }
        }
        for key in childrenMap.keys {
            childrenMap[key]?.sort { (elements[indexByID[$0]!].zIndex) < (elements[indexByID[$1]!].zIndex) }
        }

        // Update levels and sizes recursively
        func syncLevels(parentID: UUID, level: Int) {
            for cid in childrenMap[parentID] ?? [] {
                guard let idx = indexByID[cid] else { continue }
                elements[idx].mindMapLevel = level
                elements[idx].mindMapLayout = layoutStyle
                let sz = recommendedSize(for: elements[idx].text, level: level)
                elements[idx].frame.width = sz.width
                elements[idx].frame.height = sz.height
                syncLevels(parentID: cid, level: level + 1)
            }
        }
        syncLevels(parentID: rootID, level: 1)

        let hGap = 72.0
        let vGap = 20.0

        func subtreeHeight(id: UUID) -> Double {
            guard let idx = indexByID[id] else { return 40 }
            let ownH = elements[idx].frame.height
            if elements[idx].isMindMapCollapsed { return ownH }
            let kids = childrenMap[id] ?? []
            if kids.isEmpty { return ownH }
            let totalKids = kids.reduce(0.0) { $0 + subtreeHeight(id: $1) } + Double(kids.count - 1) * vGap
            return max(ownH, totalKids)
        }

        func placeHorizontalSubtree(id: UUID, parentEdgeX: Double, centerY: Double, direction: Double) {
            guard let idx = indexByID[id] else { return }
            let w = elements[idx].frame.width
            let h = elements[idx].frame.height
            let x = direction > 0 ? (parentEdgeX + hGap) : (parentEdgeX - hGap - w)
            elements[idx].frame = Rect2D(x: x, y: centerY - h / 2, width: w, height: h)

            if elements[idx].isMindMapCollapsed { return }
            let kids = childrenMap[id] ?? []
            guard !kids.isEmpty else { return }
            let heights = kids.map { subtreeHeight(id: $0) }
            let totalH = heights.reduce(0, +) + Double(kids.count - 1) * vGap
            var cursorY = centerY - totalH / 2
            let childAnchorX = direction > 0 ? (x + w) : x
            for (kid, kh) in zip(kids, heights) {
                placeHorizontalSubtree(id: kid, parentEdgeX: childAnchorX, centerY: cursorY + kh / 2, direction: direction)
                cursorY += kh + vGap
            }
        }

        func subtreeWidth(id: UUID) -> Double {
            guard let idx = indexByID[id] else { return 120 }
            let ownW = elements[idx].frame.width
            if elements[idx].isMindMapCollapsed { return ownW }
            let kids = childrenMap[id] ?? []
            if kids.isEmpty { return ownW }
            let totalKids = kids.reduce(0.0) { $0 + subtreeWidth(id: $1) } + Double(kids.count - 1) * 28.0
            return max(ownW, totalKids)
        }

        func placeDownSubtree(id: UUID, centerX: Double, parentBottomY: Double) {
            guard let idx = indexByID[id] else { return }
            let w = elements[idx].frame.width
            let h = elements[idx].frame.height
            let y = parentBottomY + 64.0
            elements[idx].frame = Rect2D(x: centerX - w / 2, y: y, width: w, height: h)

            if elements[idx].isMindMapCollapsed { return }
            let kids = childrenMap[id] ?? []
            guard !kids.isEmpty else { return }
            let widths = kids.map { subtreeWidth(id: $0) }
            let totalW = widths.reduce(0, +) + Double(kids.count - 1) * 28.0
            var cursorX = centerX - totalW / 2
            for (kid, kw) in zip(kids, widths) {
                placeDownSubtree(id: kid, centerX: cursorX + kw / 2, parentBottomY: y + h)
                cursorX += kw + 28.0
            }
        }

        if elements[rootIdx].isMindMapCollapsed { return }
        let topChildren = childrenMap[rootID] ?? []
        guard !topChildren.isEmpty else { return }

        switch layoutStyle {
        case .rightTree:
            let heights = topChildren.map { subtreeHeight(id: $0) }
            let totalH = heights.reduce(0, +) + Double(topChildren.count - 1) * vGap
            var cursorY = rootCenter.y - totalH / 2
            let rightEdge = elements[rootIdx].frame.maxX
            for (kid, kh) in zip(topChildren, heights) {
                placeHorizontalSubtree(id: kid, parentEdgeX: rightEdge, centerY: cursorY + kh / 2, direction: 1)
                cursorY += kh + vGap
            }

        case .balanced:
            let rightSplit = (topChildren.count + 1) / 2
            let rightKids = Array(topChildren.prefix(rightSplit))
            let leftKids = Array(topChildren.dropFirst(rightSplit))

            let rHeights = rightKids.map { subtreeHeight(id: $0) }
            let rTotal = rHeights.reduce(0, +) + Double(max(0, rightKids.count - 1)) * vGap
            var rCursor = rootCenter.y - rTotal / 2
            let rightEdge = elements[rootIdx].frame.maxX
            for (kid, kh) in zip(rightKids, rHeights) {
                placeHorizontalSubtree(id: kid, parentEdgeX: rightEdge, centerY: rCursor + kh / 2, direction: 1)
                rCursor += kh + vGap
            }

            let lHeights = leftKids.map { subtreeHeight(id: $0) }
            let lTotal = lHeights.reduce(0, +) + Double(max(0, leftKids.count - 1)) * vGap
            var lCursor = rootCenter.y - lTotal / 2
            let leftEdge = elements[rootIdx].frame.minX
            for (kid, kh) in zip(leftKids, lHeights) {
                placeHorizontalSubtree(id: kid, parentEdgeX: leftEdge, centerY: lCursor + kh / 2, direction: -1)
                lCursor += kh + vGap
            }

        case .downTree:
            let widths = topChildren.map { subtreeWidth(id: $0) }
            let totalW = widths.reduce(0, +) + Double(topChildren.count - 1) * 28.0
            var cursorX = rootCenter.x - totalW / 2
            let bottomEdge = elements[rootIdx].frame.maxY
            for (kid, kw) in zip(topChildren, widths) {
                placeDownSubtree(id: kid, centerX: cursorX + kw / 2, parentBottomY: bottomEdge)
                cursorX += kw + 28.0
            }
        }
    }

    /// Parses Markdown heading / indented bullet outline or Mermaid `mindmap` into native Mind Map nodes!
    public static func fromOutline(
        _ source: String,
        origin: Point2D = Point2D(x: 420, y: 280),
        layoutStyle: MindMapLayoutStyle = .balanced,
        renderStyle: RenderStyle = .sketchy,
        baseZIndex: Int = 1
    ) -> [CanvasElement] {
        let cleaned = MermaidEngine.extractMermaidBlock(from: source)
        let rawLines = cleaned.components(separatedBy: .newlines)

        struct OutlineItem {
            var depth: Int
            var text: String
        }

        var items: [OutlineItem] = []
        var baseIndent: Int?

        for raw in rawLines {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.lowercased() == "mindmap" || trimmed.hasPrefix("%%") { continue }

            // Markdown headings (#, ##, ###)
            if trimmed.hasPrefix("#") {
                let hashes = trimmed.prefix { $0 == "#" }.count
                let text = String(trimmed.dropFirst(hashes)).trimmingCharacters(in: .whitespaces)
                if !text.isEmpty {
                    items.append(OutlineItem(depth: max(0, hashes - 1), text: cleanMindMapLabel(text)))
                }
                continue
            }

            // Indented bullet or Mermaid mindmap line
            let leadingSpaces = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 2 : 1) }
            var label = trimmed
            if label.hasPrefix("- ") || label.hasPrefix("* ") || label.hasPrefix("+ ") {
                label = String(label.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            }
            label = cleanMindMapLabel(label)
            guard !label.isEmpty else { continue }

            if baseIndent == nil { baseIndent = leadingSpaces }
            let relIndent = max(0, leadingSpaces - (baseIndent ?? 0))
            let depth = relIndent == 0 ? (items.isEmpty ? 0 : 1) : max(1, (relIndent + 1) / 2)
            items.append(OutlineItem(depth: depth, text: label))
        }

        guard let first = items.first else { return [] }

        var nodes: [CanvasElement] = []
        var stack: [(depth: Int, id: UUID, branchIndex: Int)] = []
        var topBranchCounter = 0
        var z = baseZIndex

        let root = CanvasElement(
            kind: .mindMapNode,
            frame: Rect2D(x: origin.x - 86, y: origin.y - 28, width: 172, height: 56),
            text: first.text,
            fontSize: 18,
            strokeColor: .indigo,
            fillColor: .fillBlue,
            fillStyle: renderStyle == .architectural ? .solid : .hachure,
            strokeWidth: 2.5,
            roughness: renderStyle == .architectural ? 0 : 0.85,
            cornerRadius: 24,
            zIndex: z,
            tags: ["mindmap", "root"],
            mindMapParentID: nil,
            mindMapLevel: 0,
            mindMapLayout: layoutStyle
        )
        nodes.append(root)
        stack.append((first.depth, root.id, 0))
        z += 1

        for item in items.dropFirst() {
            while stack.count > 1 && stack.last!.depth >= item.depth {
                _ = stack.popLast()
            }
            let parent = stack.last!
            let level = stack.count
            let branchIdx: Int
            if level == 1 {
                branchIdx = topBranchCounter
                topBranchCounter += 1
            } else {
                branchIdx = parent.branchIndex
            }
            let pair = branchPalette[branchIdx % branchPalette.count]
            let node = CanvasElement(
                kind: .mindMapNode,
                frame: Rect2D(x: origin.x, y: origin.y, width: 140, height: 40),
                text: item.text,
                fontSize: level == 1 ? 15 : 13.5,
                strokeColor: pair.stroke,
                fillColor: level == 1 ? pair.fill : (renderStyle == .architectural ? .fillWhite : pair.fill),
                fillStyle: level == 1 ? (renderStyle == .architectural ? .solid : .hachure) : .solid,
                strokeWidth: level == 1 ? 2.0 : 1.6,
                roughness: renderStyle == .architectural ? 0 : 0.8,
                cornerRadius: level == 1 ? 14 : 10,
                zIndex: z,
                tags: ["mindmap"],
                mindMapParentID: parent.id,
                mindMapLevel: level,
                mindMapLayout: layoutStyle
            )
            nodes.append(node)
            stack.append((item.depth, node.id, branchIdx))
            z += 1
        }

        layoutTree(rootID: root.id, in: &nodes)
        return nodes
    }

    /// Exports a mind map rooted at `rootID` into clean Markdown bullet outline.
    public static func toMarkdownOutline(rootID: UUID, in elements: [CanvasElement]) -> String {
        var lines: [String] = []
        func walk(id: UUID, depth: Int) {
            guard let el = elements.first(where: { $0.id == id }) else { return }
            let clean = el.text.replacingOccurrences(of: "\n", with: " ")
            if depth == 0 {
                lines.append("# \(clean)")
            } else {
                let indent = String(repeating: "  ", count: depth - 1)
                lines.append("\(indent)- \(clean)")
            }
            let kids = elements
                .filter { $0.kind == .mindMapNode && $0.mindMapParentID == id }
                .sorted { $0.zIndex < $1.zIndex }
            for kid in kids {
                walk(id: kid.id, depth: depth + 1)
            }
        }
        walk(id: rootID, depth: 0)
        return lines.joined(separator: "\n")
    }

    private static func cleanMindMapLabel(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespaces)
        // Strip Mermaid mindmap root wrappers like root((Title)), [Title], (Title)
        if s.hasPrefix("root(("), s.hasSuffix("))") {
            s = String(s.dropFirst(6).dropLast(2))
        } else if s.hasPrefix("(("), s.hasSuffix("))") {
            s = String(s.dropFirst(2).dropLast(2))
        } else if (s.hasPrefix("[") && s.hasSuffix("]")) || (s.hasPrefix("(") && s.hasSuffix(")")) {
            if s.count >= 2 { s = String(s.dropFirst().dropLast()) }
        }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
    }
}
