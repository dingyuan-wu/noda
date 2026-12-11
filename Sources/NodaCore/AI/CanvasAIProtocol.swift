import Foundation

// MARK: - AI-Friendly Token-Efficient Semantic Graph IR

public struct SemanticNode: Codable, Hashable, Sendable {
    public var ref: String
    public var kind: String
    public var text: String
    public var role: String?
    public var x: Int
    public var y: Int
    public var w: Int
    public var h: Int
    public var stroke: String?
    public var fill: String?
    public var notes: String?
    public var tags: [String]?
    public var parentRef: String?
    public var rows: [[String]]?
}

public struct SemanticEdge: Codable, Hashable, Sendable {
    public var ref: String
    public var from: String
    public var to: String
    public var label: String?
    public var routing: String?
    public var dashed: Bool?
}

public struct BoardSemanticSnapshot: Codable, Hashable, Sendable {
    public var boardTitle: String
    public var pageName: String
    public var renderStyle: String
    public var themePreset: String
    public var background: String
    public var nodes: [SemanticNode]
    public var edges: [SemanticEdge]

    public func toPrettyJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(self), let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }
}

public struct SnapshotBuildResult: Sendable {
    public var snapshot: BoardSemanticSnapshot
    public var refToUUID: [String: UUID]
    public var uuidToRef: [UUID: String]
}

// MARK: - Deterministic AI / MCP Surgical Patch Operations

public struct CanvasOperation: Codable, Hashable, Sendable {
    public var op: String
    /// Optional ephemeral alias assigned by AI for a newly created element so later ops can reference it.
    public var ref: String?
    /// Existing ref (e.g. "n1") or UUID string to mutate/delete.
    public var target: String?
    public var targets: [String]?
    public var kind: String?
    public var text: String?
    public var role: String?
    public var notes: String?
    public var tags: [String]?
    public var linkURL: String?
    public var stroke: String?
    public var fill: String?
    public var x: Double?
    public var y: Double?
    public var w: Double?
    public var h: Double?
    /// Relative placement next to another node ref ("right", "left", "above", "below").
    public var near: String?
    public var placement: String?
    public var locked: Bool?
    /// Connector fields
    public var from: String?
    public var to: String?
    public var label: String?
    public var routing: String?
    public var dashed: Bool?
    /// Mind map fields
    public var parent: String?
    public var children: [String]?
    public var layout: String?
    /// Table fields
    public var rows: [[String]]?
    public var row: Int?
    public var col: Int?
    public var value: String?
    /// Board style fields
    public var theme: String?
    public var background: String?
    public var renderStyle: String?
    /// Typography overrides
    public var verticalAlign: String?
    public var textColor: String?

    public init(
        op: String,
        ref: String? = nil,
        target: String? = nil,
        targets: [String]? = nil,
        kind: String? = nil,
        text: String? = nil,
        role: String? = nil,
        notes: String? = nil,
        tags: [String]? = nil,
        linkURL: String? = nil,
        stroke: String? = nil,
        fill: String? = nil,
        x: Double? = nil,
        y: Double? = nil,
        w: Double? = nil,
        h: Double? = nil,
        near: String? = nil,
        placement: String? = nil,
        locked: Bool? = nil,
        from: String? = nil,
        to: String? = nil,
        label: String? = nil,
        routing: String? = nil,
        dashed: Bool? = nil,
        parent: String? = nil,
        children: [String]? = nil,
        layout: String? = nil,
        rows: [[String]]? = nil,
        row: Int? = nil,
        col: Int? = nil,
        value: String? = nil,
        theme: String? = nil,
        background: String? = nil,
        renderStyle: String? = nil,
        verticalAlign: String? = nil,
        textColor: String? = nil
    ) {
        self.op = op
        self.ref = ref
        self.target = target
        self.targets = targets
        self.kind = kind
        self.text = text
        self.role = role
        self.notes = notes
        self.tags = tags
        self.linkURL = linkURL
        self.stroke = stroke
        self.fill = fill
        self.x = x
        self.y = y
        self.w = w
        self.h = h
        self.near = near
        self.placement = placement
        self.locked = locked
        self.from = from
        self.to = to
        self.label = label
        self.routing = routing
        self.dashed = dashed
        self.parent = parent
        self.children = children
        self.layout = layout
        self.rows = rows
        self.row = row
        self.col = col
        self.value = value
        self.theme = theme
        self.background = background
        self.renderStyle = renderStyle
        self.verticalAlign = verticalAlign
        self.textColor = textColor
    }
}

public struct CanvasPatchBatch: Codable, Hashable, Sendable {
    public var summary: String?
    public var operations: [CanvasOperation]

    public init(summary: String? = nil, operations: [CanvasOperation]) {
        self.summary = summary
        self.operations = operations
    }
}

public struct PatchApplyReport: Sendable {
    public var summary: String
    public var appliedCount: Int
    public var createdIDs: [UUID]
    public var updatedIDs: [UUID]
    public var deletedIDs: [UUID]
    public var logs: [String]
    public var warnings: [String]
}

// MARK: - Snapshot Builder & Patch Execution Engine

public enum CanvasAIProtocol {
    /// Builds a compact, LLM-friendly semantic graph IR with short deterministic refs (`n1`, `t1`, `m1`, `e1`).
    public static func buildSnapshot(for document: BoardDocument) -> SnapshotBuildResult {
        var refToUUID: [String: UUID] = [:]
        var uuidToRef: [UUID: String] = [:]

        var nodeIdx = 1
        var tableIdx = 1
        var mmIdx = 1
        var frameIdx = 1
        var edgeIdx = 1

        let sorted = document.sortedElements
        for el in sorted {
            let ref: String
            switch el.kind {
            case .arrow, .line:
                ref = "e\(edgeIdx)"; edgeIdx += 1
            case .table:
                ref = "t\(tableIdx)"; tableIdx += 1
            case .mindMapNode:
                ref = "m\(mmIdx)"; mmIdx += 1
            case .frame:
                ref = "f\(frameIdx)"; frameIdx += 1
            default:
                ref = "n\(nodeIdx)"; nodeIdx += 1
            }
            refToUUID[ref] = el.id
            uuidToRef[el.id] = ref
        }

        var semanticNodes: [SemanticNode] = []
        var semanticEdges: [SemanticEdge] = []

        for el in sorted {
            guard let ref = uuidToRef[el.id] else { continue }
            if el.kind.isConnector {
                let fromRef = el.startBinding.flatMap { uuidToRef[$0.elementID] } ?? "free"
                let toRef = el.endBinding.flatMap { uuidToRef[$0.elementID] } ?? "free"
                semanticEdges.append(
                    SemanticEdge(
                        ref: ref,
                        from: fromRef,
                        to: toRef,
                        label: el.text.isEmpty ? nil : el.text,
                        routing: el.routing.rawValue,
                        dashed: el.strokeStyle == .dashed ? true : nil
                    )
                )
            } else if el.kind != .freehand {
                let b = el.frame.standardized
                semanticNodes.append(
                    SemanticNode(
                        ref: ref,
                        kind: el.kind.rawValue,
                        text: el.text,
                        role: el.semanticRole?.rawValue,
                        x: Int(b.x.rounded()),
                        y: Int(b.y.rounded()),
                        w: Int(b.width.rounded()),
                        h: Int(b.height.rounded()),
                        stroke: el.strokeColor.hex,
                        fill: el.fillColor.isClear ? nil : el.fillColor.hex,
                        notes: el.notes.isEmpty ? nil : el.notes,
                        tags: el.tags.isEmpty ? nil : el.tags,
                        parentRef: el.mindMapParentID.flatMap { uuidToRef[$0] },
                        rows: el.tableData?.rows
                    )
                )
            }
        }

        let pageName = document.pages.indices.contains(document.activePageIndex)
            ? document.pages[document.activePageIndex].name
            : "主画布"

        let snapshot = BoardSemanticSnapshot(
            boardTitle: document.title,
            pageName: pageName,
            renderStyle: document.renderStyle.rawValue,
            themePreset: document.themePreset.rawValue,
            background: document.background.rawValue,
            nodes: semanticNodes,
            edges: semanticEdges
        )
        return SnapshotBuildResult(snapshot: snapshot, refToUUID: refToUUID, uuidToRef: uuidToRef)
    }

    /// Extracts and decodes a `CanvasPatchBatch` from an LLM response (handles ```json fences cleanly).
    public static func decodePatchBatch(from rawText: String) throws -> CanvasPatchBatch {
        let cleaned = extractJSONBlock(from: rawText)
        guard let data = cleaned.data(using: .utf8) else {
            throw AIDiagramError.invalidResponse("AI 返回的 Patch JSON 无法读取。")
        }
        return try JSONDecoder().decode(CanvasPatchBatch.self, from: data)
    }

    /// Applies an atomic batch of AI / MCP operations deterministically onto `document`.
    public static func apply(
        batch: CanvasPatchBatch,
        to document: inout BoardDocument,
        initialRefMap: [String: UUID] = [:]
    ) -> PatchApplyReport {
        var refMap = initialRefMap
        var createdIDs: [UUID] = []
        var updatedIDs: [UUID] = []
        var deletedIDs: [UUID] = []
        var logs: [String] = []
        var warnings: [String] = []
        var applied = 0
        var nextZ = (document.elements.map(\.zIndex).max() ?? 0) + 1

        func resolveID(_ token: String?) -> UUID? {
            guard let token, !token.isEmpty else { return nil }
            if let mapped = refMap[token] { return mapped }
            if let uuid = UUID(uuidString: token) { return uuid }
            // Fallback: match by exact node text for resilience
            if let byText = document.elements.first(where: { $0.text.caseInsensitiveCompare(token) == .orderedSame }) {
                return byText.id
            }
            return nil
        }

        for op in batch.operations {
            switch op.op {
            case "createNode":
                let kind = ElementKind(rawValue: op.kind ?? "roundedRectangle") ?? .roundedRectangle
                let role = op.role.flatMap { SemanticRole(rawValue: $0) }
                let w = op.w ?? (kind == .diamond ? 168 : (kind == .database ? 150 : 172))
                let h = op.h ?? (kind == .diamond ? 100 : (kind == .database ? 88 : 74))

                let origin: Point2D
                if let x = op.x, let y = op.y {
                    origin = Point2D(x: x, y: y)
                } else if let nearID = resolveID(op.near), let anchorEl = document.element(withID: nearID) {
                    let b = anchorEl.frame.standardized
                    switch (op.placement ?? "right").lowercased() {
                    case "left": origin = Point2D(x: b.minX - w - 80, y: b.midY - h / 2)
                    case "above", "top": origin = Point2D(x: b.midX - w / 2, y: b.minY - h - 75)
                    case "below", "bottom": origin = Point2D(x: b.midX - w / 2, y: b.maxY + 75)
                    default: origin = Point2D(x: b.maxX + 80, y: b.midY - h / 2)
                    }
                } else if let bounds = document.contentBounds {
                    origin = Point2D(x: bounds.maxX + 90, y: bounds.minY)
                } else {
                    origin = Point2D(x: 160, y: 160)
                }

                let stroke = resolveColor(op.stroke) ?? .indigo
                let fill = resolveColor(op.fill) ?? .fillBlue
                let vAlign = op.verticalAlign.flatMap { TextVerticalAlignment(rawValue: $0.lowercased()) } ?? .middle
                let txtColor = resolveColor(op.textColor)
                let el = CanvasElement(
                    kind: kind,
                    frame: Rect2D(x: origin.x, y: origin.y, width: w, height: h),
                    text: op.text ?? "New Node",
                    textVerticalAlignment: vAlign,
                    textColor: txtColor,
                    strokeColor: stroke,
                    fillColor: fill,
                    fillStyle: document.renderStyle == .architectural ? .solid : .hachure,
                    roughness: document.renderStyle == .architectural ? 0 : 1.0,
                    zIndex: nextZ,
                    tags: op.tags ?? [],
                    iconName: role?.defaultIcon,
                    semanticRole: role,
                    notes: op.notes ?? "",
                    linkURL: op.linkURL
                )
                nextZ += 1
                document.elements.append(el)
                if let alias = op.ref { refMap[alias] = el.id }
                createdIDs.append(el.id)
                applied += 1
                logs.append("＋ 新增节点「\(el.text.replacingOccurrences(of: "\n", with: " "))」")

            case "updateNode":
                guard let id = resolveID(op.target),
                      let idx = document.elements.firstIndex(where: { $0.id == id }) else {
                    warnings.append("未找到要更新的节点：\(op.target ?? "nil")")
                    continue
                }
                if let txt = op.text { document.elements[idx].text = txt }
                if let s = resolveColor(op.stroke) { document.elements[idx].strokeColor = s }
                if let f = resolveColor(op.fill) { document.elements[idx].fillColor = f }
                if let tc = resolveColor(op.textColor) { document.elements[idx].textColor = tc }
                if let va = op.verticalAlign.flatMap({ TextVerticalAlignment(rawValue: $0.lowercased()) }) {
                    document.elements[idx].textVerticalAlignment = va
                }
                if let r = op.role.flatMap({ SemanticRole(rawValue: $0) }) {
                    document.elements[idx].semanticRole = r
                    if document.elements[idx].iconName == nil {
                        document.elements[idx].iconName = r.defaultIcon
                    }
                }
                if let notes = op.notes { document.elements[idx].notes = notes }
                if let tags = op.tags { document.elements[idx].tags = tags }
                if let url = op.linkURL { document.elements[idx].linkURL = url }
                if let x = op.x { document.elements[idx].frame.x = x }
                if let y = op.y { document.elements[idx].frame.y = y }
                if let w = op.w { document.elements[idx].frame.width = max(w, 32) }
                if let h = op.h { document.elements[idx].frame.height = max(h, 24) }
                if let locked = op.locked { document.elements[idx].isLocked = locked }
                if document.elements[idx].kind == .mindMapNode {
                    let root = MindMapLayoutEngine.rootID(for: id, in: document.elements)
                    var els = document.elements
                    MindMapLayoutEngine.layoutTree(rootID: root, in: &els)
                    document.elements = els
                }
                updatedIDs.append(id)
                applied += 1
                logs.append("✎ 更新节点「\(document.elements[idx].text.replacingOccurrences(of: "\n", with: " "))」")

            case "deleteNode":
                guard let id = resolveID(op.target) else {
                    warnings.append("未找到要删除的节点：\(op.target ?? "nil")")
                    continue
                }
                var removing: Set<UUID> = [id]
                if document.element(withID: id)?.kind == .mindMapNode {
                    removing.formUnion(MindMapLayoutEngine.descendantIDs(of: id, in: document.elements, includeSelf: true))
                }
                document.elements.removeAll { removing.contains($0.id) }
                for idx in document.elements.indices {
                    if let sb = document.elements[idx].startBinding, removing.contains(sb.elementID) {
                        document.elements[idx].startBinding = nil
                    }
                    if let eb = document.elements[idx].endBinding, removing.contains(eb.elementID) {
                        document.elements[idx].endBinding = nil
                    }
                }
                deletedIDs.append(contentsOf: removing)
                applied += 1
                logs.append("✕ 删除节点 \(op.target ?? "")")

            case "connect":
                guard let srcID = resolveID(op.from),
                      let dstID = resolveID(op.to),
                      let srcEl = document.element(withID: srcID),
                      let dstEl = document.element(withID: dstID) else {
                    warnings.append("连线失败：找不到端点 \(op.from ?? "?") -> \(op.to ?? "?")")
                    continue
                }
                let routing = op.routing.flatMap { ConnectorRouting(rawValue: $0) }
                    ?? (document.renderStyle == .architectural ? .orthogonal : .curved)
                let startPt = srcEl.anchorPoint(for: .auto, toward: dstEl.frame.center)
                let endPt = dstEl.anchorPoint(for: .auto, toward: srcEl.frame.center)
                let arrow = CanvasElement(
                    kind: .arrow,
                    frame: .zero,
                    points: [startPt, endPt],
                    text: op.label ?? "",
                    fontSize: 12,
                    strokeColor: resolveColor(op.stroke) ?? .ink,
                    strokeWidth: 2,
                    strokeStyle: op.dashed == true ? .dashed : .solid,
                    roughness: document.renderStyle == .architectural ? 0 : 0.9,
                    zIndex: nextZ,
                    startBinding: ElementBinding(elementID: srcID, anchor: .auto),
                    endBinding: ElementBinding(elementID: dstID, anchor: .auto),
                    routing: routing,
                    endArrowHead: .openArrow
                )
                nextZ += 1
                document.elements.append(arrow)
                if let alias = op.ref { refMap[alias] = arrow.id }
                createdIDs.append(arrow.id)
                applied += 1
                logs.append("→ 连线 \(srcEl.text.prefix(12)) → \(dstEl.text.prefix(12))")

            case "createMindMap":
                let origin = Point2D(x: op.x ?? 420, y: op.y ?? 280)
                let layout = op.layout.flatMap { MindMapLayoutStyle(rawValue: $0) } ?? .balanced
                let branches = op.children ?? ["分支一", "分支二", "分支三"]
                let nodes = MindMapLayoutEngine.createStarterMindMap(
                    at: origin,
                    rootTitle: op.text ?? "核心主题",
                    branches: branches,
                    layoutStyle: layout,
                    renderStyle: document.renderStyle,
                    baseZIndex: nextZ
                )
                nextZ += nodes.count
                document.elements.append(contentsOf: nodes)
                if let alias = op.ref, let root = nodes.first { refMap[alias] = root.id }
                createdIDs.append(contentsOf: nodes.map(\.id))
                applied += 1
                logs.append("＋ 创建思维导图「\(op.text ?? "核心主题")」(\(nodes.count) 节点)")

            case "addMindMapChildren":
                guard let pid = resolveID(op.parent ?? op.target),
                      let parentEl = document.element(withID: pid),
                      parentEl.kind == .mindMapNode,
                      let items = op.children, !items.isEmpty else {
                    warnings.append("未能追加导图子节点：目标不是有效的导图节点")
                    continue
                }
                let rootID = MindMapLayoutEngine.rootID(for: pid, in: document.elements)
                let newLevel = parentEl.mindMapLevel + 1
                let existingKids = document.elements.filter { $0.kind == .mindMapNode && $0.mindMapParentID == pid }.count
                for (i, title) in items.enumerated() {
                    let pair: (stroke: CanvasColor, fill: CanvasColor) = parentEl.mindMapLevel == 0
                        ? MindMapLayoutEngine.branchPalette[(existingKids + i) % MindMapLayoutEngine.branchPalette.count]
                        : (stroke: parentEl.strokeColor, fill: document.renderStyle == .architectural ? CanvasColor.fillWhite : parentEl.fillColor)
                    let child = CanvasElement(
                        kind: .mindMapNode,
                        frame: Rect2D(x: parentEl.frame.maxX + 70, y: parentEl.frame.minY, width: 130, height: 38),
                        text: title,
                        fontSize: newLevel == 1 ? 15 : 13.5,
                        strokeColor: pair.stroke,
                        fillColor: pair.fill,
                        fillStyle: .solid,
                        strokeWidth: newLevel == 1 ? 2.0 : 1.6,
                        roughness: document.renderStyle == .architectural ? 0 : 0.8,
                        cornerRadius: newLevel == 1 ? 14 : 10,
                        zIndex: nextZ,
                        tags: ["mindmap"],
                        mindMapParentID: pid,
                        mindMapLevel: newLevel,
                        mindMapLayout: parentEl.mindMapLayout ?? .balanced
                    )
                    nextZ += 1
                    document.elements.append(child)
                    createdIDs.append(child.id)
                }
                var els = document.elements
                MindMapLayoutEngine.layoutTree(rootID: rootID, in: &els)
                document.elements = els
                applied += 1
                logs.append("＋ 为「\(parentEl.text)」追加 \(items.count) 个导图子节点")

            case "createTable":
                guard let rows = op.rows, !rows.isEmpty else { continue }
                let tblData = TableData(rows: rows, hasHeaderRow: true, stripedRows: true)
                let w = op.w ?? max(340, min(680, Double(tblData.colCount) * 126))
                let h = op.h ?? max(140, min(500, Double(tblData.rowCount) * 44))
                let pos: Point2D
                if let x = op.x, let y = op.y {
                    pos = Point2D(x: x, y: y)
                } else if let b = document.contentBounds {
                    pos = Point2D(x: b.minX, y: b.maxY + 70)
                } else {
                    pos = Point2D(x: 120, y: 120)
                }
                let el = CanvasElement(
                    kind: .table,
                    frame: Rect2D(x: pos.x, y: pos.y, width: w, height: h),
                    fontSize: 13.5,
                    strokeColor: .ink,
                    fillColor: .fillWhite,
                    fillStyle: .solid,
                    strokeWidth: 1.8,
                    roughness: document.renderStyle == .architectural ? 0 : 0.75,
                    cornerRadius: 10,
                    zIndex: nextZ,
                    tags: ["table"],
                    semanticRole: .dataTable,
                    tableData: tblData
                )
                nextZ += 1
                document.elements.append(el)
                if let alias = op.ref { refMap[alias] = el.id }
                createdIDs.append(el.id)
                applied += 1
                logs.append("＋ 创建表格 (\(tblData.rowCount)×\(tblData.colCount))")

            case "updateTableCell":
                guard let id = resolveID(op.target),
                      let idx = document.elements.firstIndex(where: { $0.id == id && $0.kind == .table }),
                      let r = op.row, let c = op.col, let val = op.value else {
                    warnings.append("更新单元格失败：参数无效")
                    continue
                }
                document.elements[idx].tableData?.setCell(row: r, col: c, value: val)
                updatedIDs.append(id)
                applied += 1
                logs.append("✎ 更新表格单元格 [\(r),\(c)] = \(val)")

            case "groupInFrame":
                let memberIDs = (op.targets ?? []).compactMap { resolveID($0) }
                let boxes = memberIDs.compactMap { document.element(withID: $0)?.boundingBox }
                guard let first = boxes.first else { continue }
                let union = boxes.dropFirst().reduce(first) { $0.union($1) }
                let minZ = (document.elements.map(\.zIndex).min() ?? 1) - 1
                let frame = CanvasElement(
                    kind: .frame,
                    frame: Rect2D(x: union.x - 28, y: union.y - 42, width: union.width + 56, height: union.height + 68),
                    text: op.text ?? "Group",
                    fontSize: 13.5,
                    strokeColor: resolveColor(op.stroke) ?? .slate,
                    fillColor: resolveColor(op.fill) ?? .fillSlate,
                    fillStyle: .solid,
                    strokeWidth: 1.5,
                    strokeStyle: .dashed,
                    roughness: document.renderStyle == .architectural ? 0 : 0.6,
                    opacity: 0.5,
                    zIndex: minZ,
                    tags: ["group"],
                    semanticRole: .group
                )
                document.elements.append(frame)
                if let alias = op.ref { refMap[alias] = frame.id }
                createdIDs.append(frame.id)
                applied += 1
                logs.append("＋ 创建分组框「\(frame.text)」")

            case "setBoardStyle":
                if let themeStr = op.theme, let preset = CanvasThemePreset(rawValue: themeStr) {
                    document.themePreset = preset
                }
                if let bgStr = op.background, let bg = CanvasBackground(rawValue: bgStr) {
                    document.background = bg
                }
                if let styleStr = op.renderStyle, let st = RenderStyle(rawValue: styleStr) {
                    document.renderStyle = st
                    for idx in document.elements.indices {
                        document.elements[idx].roughness = st == .architectural ? 0.0 : 1.0
                    }
                }
                applied += 1
                logs.append("🎨 调整画布主题/画风")

            default:
                warnings.append("未知操作：\(op.op)")
            }
        }

        return PatchApplyReport(
            summary: batch.summary ?? "已完成 \(applied) 项画布操作",
            appliedCount: applied,
            createdIDs: createdIDs,
            updatedIDs: updatedIDs,
            deletedIDs: deletedIDs,
            logs: logs,
            warnings: warnings
        )
    }

    private static func extractJSONBlock(from text: String) -> String {
        if let start = text.range(of: "```json", options: .caseInsensitive),
           let end = text.range(of: "```", range: start.upperBound..<text.endIndex) {
            return String(text[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.range(of: "```"),
           let end = text.range(of: "```", range: start.upperBound..<text.endIndex) {
            return String(text[start.upperBound..<end.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let firstBrace = text.firstIndex(of: "{"), let lastBrace = text.lastIndex(of: "}") {
            return String(text[firstBrace...lastBrace])
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func resolveColor(_ raw: String?) -> CanvasColor? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        if raw.hasPrefix("#") { return CanvasColor(hex: raw) }
        switch raw.lowercased() {
        case "ink", "black": return .ink
        case "white": return .white
        case "slate", "gray": return .slate
        case "red": return .red
        case "orange": return .orange
        case "amber", "yellow": return .amber
        case "green": return .green
        case "teal", "cyan": return .teal
        case "blue": return .blue
        case "indigo": return .indigo
        case "purple", "violet": return .purple
        case "pink": return .pink
        case "fillblue": return .fillBlue
        case "fillgreen": return .fillGreen
        case "fillyellow": return .fillYellow
        case "fillorange": return .fillOrange
        case "fillred": return .fillRed
        case "fillpurple": return .fillPurple
        case "fillteal": return .fillTeal
        case "fillslate": return .fillSlate
        case "fillwhite": return .fillWhite
        case "clear", "none", "transparent": return .clear
        default: return nil
        }
    }
}
