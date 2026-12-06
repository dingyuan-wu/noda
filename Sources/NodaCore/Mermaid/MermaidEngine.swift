import Foundation

/// Bidirectional Mermaid Flowchart/Graph <-> Noda BoardDocument engine with automatic layered layout.
public enum MermaidEngine {
    public enum Direction: String, Sendable {
        case topDown = "TD"
        case leftRight = "LR"
        case bottomTop = "BT"
        case rightLeft = "RL"
    }

    public struct ParsedNode: Sendable {
        public var key: String
        public var label: String
        public var kind: ElementKind
        public var subgraph: String?
    }

    public struct ParsedEdge: Sendable {
        public var from: String
        public var to: String
        public var label: String
        public var dashed: Bool
        public var hasArrow: Bool
    }

    public struct ParsedGraph: Sendable {
        public var direction: Direction
        public var nodes: [ParsedNode]
        public var edges: [ParsedEdge]
        public var subgraphs: [String]
    }

    public static func parse(_ source: String) -> ParsedGraph {
        let cleaned = extractMermaidBlock(from: source)
        let lines = cleaned
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("%%") }

        var direction: Direction = .topDown
        var nodesByKey: [String: ParsedNode] = [:]
        var nodeOrder: [String] = []
        var edges: [ParsedEdge] = []
        var subgraphStack: [String] = []
        var subgraphs: [String] = []

        func registerNode(_ key: String, label: String? = nil, kind: ElementKind? = nil) {
            let trimmedKey = key.trimmingCharacters(in: .whitespaces)
            guard !trimmedKey.isEmpty else { return }
            if var existing = nodesByKey[trimmedKey] {
                if let label, !label.isEmpty, existing.label == existing.key {
                    existing.label = label
                }
                if let kind, existing.kind == .roundedRectangle {
                    existing.kind = kind
                }
                if existing.subgraph == nil, let currentSub = subgraphStack.last {
                    existing.subgraph = currentSub
                }
                nodesByKey[trimmedKey] = existing
            } else {
                let node = ParsedNode(
                    key: trimmedKey,
                    label: (label?.isEmpty == false ? label! : trimmedKey),
                    kind: kind ?? .roundedRectangle,
                    subgraph: subgraphStack.last
                )
                nodesByKey[trimmedKey] = node
                nodeOrder.append(trimmedKey)
            }
        }

        for rawLine in lines {
            let line = rawLine.trimmingCharacters(in: CharacterSet(charactersIn: "; "))
            let lower = line.lowercased()

            if lower.hasPrefix("flowchart ") || lower.hasPrefix("graph ") {
                let parts = line.split(whereSeparator: \.isWhitespace)
                if parts.count >= 2 {
                    switch parts[1].uppercased() {
                    case "LR": direction = .leftRight
                    case "RL": direction = .rightLeft
                    case "BT": direction = .bottomTop
                    default: direction = .topDown
                    }
                }
                continue
            }

            if lower.hasPrefix("subgraph ") {
                let rawTitle = String(line.dropFirst("subgraph ".count)).trimmingCharacters(in: .whitespaces)
                let title = cleanSubgraphTitle(rawTitle)
                subgraphStack.append(title)
                if !subgraphs.contains(title) {
                    subgraphs.append(title)
                }
                continue
            }

            if lower == "end" {
                _ = subgraphStack.popLast()
                continue
            }

            if lower.hasPrefix("style ") || lower.hasPrefix("classdef ") || lower.hasPrefix("class ") || lower.hasPrefix("linkstyle ") {
                continue
            }

            // Try parsing edge expressions (supports chained A --> B --> C)
            if let parsedEdges = parseEdgeLine(line) {
                for seg in parsedEdges {
                    let left = parseNodeToken(seg.fromRaw)
                    let right = parseNodeToken(seg.toRaw)
                    registerNode(left.key, label: left.label, kind: left.kind)
                    registerNode(right.key, label: right.label, kind: right.kind)
                    edges.append(
                        ParsedEdge(
                            from: left.key,
                            to: right.key,
                            label: seg.label,
                            dashed: seg.dashed,
                            hasArrow: seg.hasArrow
                        )
                    )
                }
                continue
            }

            // Standalone node declaration
            let single = parseNodeToken(line)
            if !single.key.isEmpty && !single.key.contains(" ") {
                registerNode(single.key, label: single.label, kind: single.kind)
            }
        }

        let orderedNodes = nodeOrder.compactMap { nodesByKey[$0] }
        return ParsedGraph(direction: direction, nodes: orderedNodes, edges: edges, subgraphs: subgraphs)
    }

    /// Generates auto-laid-out native Noda `CanvasElement`s from Mermaid flowchart OR `mindmap` syntax.
    public static func generateElements(
        from mermaid: String,
        origin: Point2D = Point2D(x: 80, y: 80),
        baseZIndex: Int = 1,
        renderStyle: RenderStyle = .sketchy
    ) -> [CanvasElement] {
        let extracted = extractMermaidBlock(from: mermaid)
        let firstNonEmpty = extracted
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && !$0.hasPrefix("%%") } ?? ""
        if firstNonEmpty.lowercased().hasPrefix("mindmap") {
            return MindMapLayoutEngine.fromOutline(
                extracted,
                origin: Point2D(x: origin.x + 300, y: origin.y + 200),
                layoutStyle: .balanced,
                renderStyle: renderStyle,
                baseZIndex: baseZIndex
            )
        }

        let graph = parse(mermaid)
        guard !graph.nodes.isEmpty else { return [] }

        // 1. Topological layer assignment (longest path from roots, cycle-safe)
        var inDegree: [String: Int] = [:]
        var outgoing: [String: [String]] = [:]
        for node in graph.nodes {
            inDegree[node.key] = 0
            outgoing[node.key] = []
        }
        for edge in graph.edges {
            outgoing[edge.from, default: []].append(edge.to)
            inDegree[edge.to, default: 0] += 1
        }

        var rank: [String: Int] = [:]
        var queue = graph.nodes.filter { (inDegree[$0.key] ?? 0) == 0 }.map(\.key)
        if queue.isEmpty, let first = graph.nodes.first?.key {
            queue = [first]
        }
        var visited = Set<String>()
        var head = 0
        while head < queue.count {
            let current = queue[head]
            head += 1
            visited.insert(current)
            let curRank = rank[current] ?? 0
            for next in outgoing[current] ?? [] {
                if !visited.contains(next) {
                    rank[next] = max(rank[next] ?? 0, curRank + 1)
                    if !queue.contains(next) {
                        queue.append(next)
                    }
                }
            }
        }
        for node in graph.nodes where rank[node.key] == nil {
            rank[node.key] = 0
        }

        // Group nodes by layer
        var layers: [Int: [ParsedNode]] = [:]
        for node in graph.nodes {
            layers[rank[node.key] ?? 0, default: []].append(node)
        }
        let sortedLayerKeys = layers.keys.sorted()

        let isHorizontal = graph.direction == .leftRight || graph.direction == .rightLeft
        let hSpacing = isHorizontal ? 250.0 : 220.0
        let vSpacing = isHorizontal ? 130.0 : 145.0

        var nodeElementsByKey: [String: CanvasElement] = [:]
        var z = baseZIndex + graph.subgraphs.count + 1

        let maxLayerCount = layers.values.map(\.count).max() ?? 1

        for (layerIndex, layerKey) in sortedLayerKeys.enumerated() {
            let nodesInLayer = layers[layerKey] ?? []
            let count = nodesInLayer.count
            let effectiveLayerIndex = (graph.direction == .rightLeft || graph.direction == .bottomTop)
                ? (sortedLayerKeys.count - 1 - layerIndex)
                : layerIndex

            for (slotIndex, node) in nodesInLayer.enumerated() {
                let width = max(140.0, min(230.0, Double(maxLineLength(node.label)) * 9.2 + 44.0))
                let lineCount = max(1, node.label.components(separatedBy: "\n").count)
                let baseHeight: Double = node.kind == .diamond ? 96 : (node.kind == .database ? 84 : 62)
                let height = baseHeight + Double(lineCount - 1) * 20

                let centeredSlot = Double(slotIndex) - Double(count - 1) / 2.0 + Double(maxLayerCount - 1) / 2.0

                let x: Double
                let y: Double
                if isHorizontal {
                    x = origin.x + Double(effectiveLayerIndex) * hSpacing
                    y = origin.y + centeredSlot * vSpacing
                } else {
                    x = origin.x + centeredSlot * hSpacing
                    y = origin.y + Double(effectiveLayerIndex) * vSpacing
                }

                let (stroke, fill) = palette(for: node.kind, index: z)
                let element = CanvasElement(
                    kind: node.kind,
                    frame: Rect2D(x: x, y: y, width: width, height: height),
                    text: node.label,
                    fontSize: 15,
                    strokeColor: stroke,
                    fillColor: fill,
                    fillStyle: renderStyle == .architectural ? .solid : .hachure,
                    strokeWidth: 2,
                    roughness: renderStyle == .architectural ? 0 : 1.0,
                    zIndex: z,
                    tags: node.subgraph.map { [$0] } ?? []
                )
                nodeElementsByKey[node.key] = element
                z += 1
            }
        }

        var result: [CanvasElement] = []

        // 2. Subgraph frames behind their nodes
        var frameZ = baseZIndex
        for subTitle in graph.subgraphs {
            let memberBoxes = graph.nodes
                .filter { $0.subgraph == subTitle }
                .compactMap { nodeElementsByKey[$0.key]?.boundingBox }
            guard let first = memberBoxes.first else { continue }
            let union = memberBoxes.dropFirst().reduce(first) { $0.union($1) }
            let padded = Rect2D(
                x: union.x - 28,
                y: union.y - 42,
                width: union.width + 56,
                height: union.height + 68
            )
            let frameEl = CanvasElement(
                kind: .frame,
                frame: padded,
                text: subTitle,
                fontSize: 14,
                strokeColor: .slate,
                fillColor: .fillSlate,
                fillStyle: .solid,
                strokeWidth: 1.5,
                strokeStyle: .dashed,
                roughness: renderStyle == .architectural ? 0 : 0.6,
                opacity: 0.55,
                zIndex: frameZ,
                tags: ["group", subTitle]
            )
            result.append(frameEl)
            frameZ += 1
        }

        // 3. Append nodes in deterministic order
        for node in graph.nodes {
            if let el = nodeElementsByKey[node.key] {
                result.append(el)
            }
        }

        // 4. Create bound connectors
        for edge in graph.edges {
            guard let fromEl = nodeElementsByKey[edge.from], let toEl = nodeElementsByKey[edge.to] else { continue }
            let startAnchor: AnchorSide = isHorizontal
                ? (fromEl.frame.midX <= toEl.frame.midX ? .right : .left)
                : (fromEl.frame.midY <= toEl.frame.midY ? .bottom : .top)
            let endAnchor: AnchorSide = isHorizontal
                ? (fromEl.frame.midX <= toEl.frame.midX ? .left : .right)
                : (fromEl.frame.midY <= toEl.frame.midY ? .top : .bottom)

            let connector = CanvasElement(
                kind: edge.hasArrow ? .arrow : .line,
                frame: .zero,
                points: [fromEl.anchorPoint(for: startAnchor), toEl.anchorPoint(for: endAnchor)],
                text: edge.label,
                fontSize: 12,
                strokeColor: .ink,
                strokeWidth: 2,
                strokeStyle: edge.dashed ? .dashed : .solid,
                roughness: renderStyle == .architectural ? 0 : 0.9,
                zIndex: z,
                startBinding: ElementBinding(elementID: fromEl.id, anchor: startAnchor),
                endBinding: ElementBinding(elementID: toEl.id, anchor: endAnchor),
                routing: renderStyle == .architectural ? .orthogonal : .curved,
                endArrowHead: edge.hasArrow ? .openArrow : .none
            )
            result.append(connector)
            z += 1
        }

        return result
    }

    /// Exports native shapes & bound arrows back into clean Mermaid flowchart syntax.
    public static func export(document: BoardDocument) -> String {
        let shapeNodes = document.sortedElements.filter { $0.kind.isClosedShape && $0.kind != .frame }
        guard !shapeNodes.isEmpty else {
            return "flowchart TD\n    A[Start] --> B[End]"
        }

        // Infer orientation from bounding box aspect ratio
        let bounds = document.contentBounds ?? Rect2D(x: 0, y: 0, width: 400, height: 400)
        let dir = bounds.width > bounds.height * 1.35 ? "LR" : "TD"

        var keyByID: [UUID: String] = [:]
        var lines: [String] = ["flowchart \(dir)"]

        for (idx, node) in shapeNodes.enumerated() {
            let key = "N\(idx + 1)"
            keyByID[node.id] = key
            let cleanLabel = (node.text.isEmpty ? node.kind.displayName : node.text)
                .replacingOccurrences(of: "\n", with: "<br/>")
                .replacingOccurrences(of: "\"", with: "'")

            let decl: String
            switch node.kind {
            case .diamond: decl = "\(key){\"\(cleanLabel)\"}"
            case .ellipse: decl = "\(key)((\"\(cleanLabel)\"))"
            case .database: decl = "\(key)[(\"\(cleanLabel)\")]"
            case .roundedRectangle: decl = "\(key)(\"\(cleanLabel)\")"
            default: decl = "\(key)[\"\(cleanLabel)\"]"
            }
            lines.append("    \(decl)")
        }

        let connectors = document.sortedElements.filter { $0.kind.isConnector }
        for conn in connectors {
            guard let srcID = conn.startBinding?.elementID,
                  let dstID = conn.endBinding?.elementID,
                  let srcKey = keyByID[srcID],
                  let dstKey = keyByID[dstID] else { continue }
            let op: String
            if conn.kind == .line {
                op = conn.strokeStyle == .dashed ? "-.-" : "---"
            } else {
                op = conn.strokeStyle == .dashed ? "-.->" : "-->"
            }
            if conn.text.isEmpty {
                lines.append("    \(srcKey) \(op) \(dstKey)")
            } else {
                let lbl = conn.text.replacingOccurrences(of: "|", with: "/")
                lines.append("    \(srcKey) \(op)|\(lbl)| \(dstKey)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Helpers

    public static func extractMermaidBlock(from text: String) -> String {
        if let startRange = text.range(of: "```mermaid", options: .caseInsensitive),
           let endRange = text.range(of: "```", range: startRange.upperBound..<text.endIndex) {
            return String(text[startRange.upperBound..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let startRange = text.range(of: "```"),
           let endRange = text.range(of: "```", range: startRange.upperBound..<text.endIndex) {
            return String(text[startRange.upperBound..<endRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct RawEdgeSegment {
        var fromRaw: String
        var toRaw: String
        var label: String
        var dashed: Bool
        var hasArrow: Bool
    }

    private static func parseEdgeLine(_ line: String) -> [RawEdgeSegment]? {
        // Regex matching Mermaid arrows with optional |label| or -- label -->
        let pattern = #"(-->|-\.->|==>|---|-\.-|--\s+([^-\n]+?)\s+-->)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = line as NSString
        let matches = regex.matches(in: line, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return nil }

        var segments: [RawEdgeSegment] = []
        var cursor = 0

        for (idx, match) in matches.enumerated() {
            let leftStr = ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                .trimmingCharacters(in: .whitespaces)
            let op = ns.substring(with: match.range)
            let nextStart = match.range.location + match.range.length
            let nextEnd = (idx + 1 < matches.count) ? matches[idx + 1].range.location : ns.length
            var rightStr = ns.substring(with: NSRange(location: nextStart, length: nextEnd - nextStart))
                .trimmingCharacters(in: .whitespaces)

            var label = ""
            if match.numberOfRanges > 2, match.range(at: 2).location != NSNotFound {
                label = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            }
            if rightStr.hasPrefix("|"), let closePipe = rightStr.dropFirst().firstIndex(of: "|") {
                label = String(rightStr[rightStr.index(after: rightStr.startIndex)..<closePipe])
                    .trimmingCharacters(in: .whitespaces)
                rightStr = String(rightStr[rightStr.index(after: closePipe)...]).trimmingCharacters(in: .whitespaces)
            }

            if !leftStr.isEmpty && !rightStr.isEmpty {
                segments.append(
                    RawEdgeSegment(
                        fromRaw: leftStr,
                        toRaw: rightStr,
                        label: label,
                        dashed: op.contains("."),
                        hasArrow: op.contains(">")
                    )
                )
            }
            cursor = nextStart
            // Skip past |label| if chained
            if let segEnd = rightStr.isEmpty ? nil : nextStart {
                _ = segEnd
            }
            // For chained edges A --> B --> C, next leftStr should be rightStr without |label|
            if idx + 1 < matches.count {
                let rawBetween = ns.substring(with: NSRange(location: nextStart, length: nextEnd - nextStart))
                if let firstPipe = rawBetween.firstIndex(of: "|"),
                   let secondPipe = rawBetween[rawBetween.index(after: firstPipe)...].firstIndex(of: "|") {
                    let advance = rawBetween.distance(from: rawBetween.startIndex, to: rawBetween.index(after: secondPipe))
                    cursor = nextStart + advance
                }
            }
        }
        return segments.isEmpty ? nil : segments
    }

    private static func parseNodeToken(_ raw: String) -> (key: String, label: String?, kind: ElementKind?) {
        let s = raw.trimmingCharacters(in: .whitespaces)
        // Order matters: longest delimiters first
        let wrappers: [(String, String, ElementKind)] = [
            ("[(", ")]", .database),
            ("((", "))", .ellipse),
            ("([", "])", .roundedRectangle),
            ("[", "]", .rectangle),
            ("{", "}", .diamond),
            ("(", ")", .roundedRectangle),
        ]
        for (open, close, kind) in wrappers {
            if let openRange = s.range(of: open), s.hasSuffix(close) {
                let key = String(s[..<openRange.lowerBound]).trimmingCharacters(in: .whitespaces)
                let labelStart = openRange.upperBound
                let labelEnd = s.index(s.endIndex, offsetBy: -close.count)
                if labelStart <= labelEnd {
                    var label = String(s[labelStart..<labelEnd]).trimmingCharacters(in: .whitespaces)
                    if label.hasPrefix("\""), label.hasSuffix("\""), label.count >= 2 {
                        label = String(label.dropFirst().dropLast())
                    }
                    label = label.replacingOccurrences(of: "<br/>", with: "\n")
                        .replacingOccurrences(of: "<br>", with: "\n")
                    return (key.isEmpty ? label : key, label, kind)
                }
            }
        }
        return (s, nil, nil)
    }

    private static func cleanSubgraphTitle(_ raw: String) -> String {
        if let open = raw.firstIndex(of: "["), let close = raw.lastIndex(of: "]"), open < close {
            return String(raw[raw.index(after: open)..<close]).trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
        }
        return raw.trimmingCharacters(in: CharacterSet(charactersIn: "\" "))
    }

    private static func maxLineLength(_ text: String) -> Int {
        text.components(separatedBy: "\n").map(\.count).max() ?? 8
    }

    private static func palette(for kind: ElementKind, index: Int) -> (CanvasColor, CanvasColor) {
        switch kind {
        case .diamond:
            return (.purple, .fillPurple)
        case .database:
            return (.green, .fillGreen)
        case .ellipse:
            return (.teal, .fillBlue)
        default:
            let pairs: [(CanvasColor, CanvasColor)] = [
                (.indigo, .fillBlue),
                (.ink, .fillYellow),
                (.teal, .fillGreen),
                (.orange, .fillOrange),
                (.purple, .fillPurple),
            ]
            return pairs[index % pairs.count]
        }
    }
}
