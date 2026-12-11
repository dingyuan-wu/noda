import AppKit
import Foundation
import Observation

public enum CanvasTool: String, CaseIterable, Sendable, Identifiable {
    case select
    case hand
    case rectangle
    case roundedRectangle
    case ellipse
    case diamond
    case database
    case stickyNote
    case frame
    case mindMap
    case table
    case arrow
    case line
    case freehand
    case text

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .select: return "选择"
        case .hand: return "抓手平移"
        case .rectangle: return "矩形"
        case .roundedRectangle: return "圆角卡片"
        case .ellipse: return "椭圆"
        case .diamond: return "判断菱形"
        case .database: return "数据库"
        case .stickyNote: return "便签"
        case .frame: return "分组框"
        case .mindMap: return "思维导图"
        case .table: return "表格"
        case .arrow: return "箭头连线"
        case .line: return "直线"
        case .freehand: return "自由画笔"
        case .text: return "文本"
        }
    }

    public var shortcutKey: String {
        switch self {
        case .select: return "V"
        case .hand: return "H"
        case .rectangle: return "R"
        case .roundedRectangle: return "U"
        case .ellipse: return "O"
        case .diamond: return "D"
        case .database: return "B"
        case .stickyNote: return "N"
        case .frame: return "F"
        case .mindMap: return "M"
        case .table: return "G"
        case .arrow: return "A"
        case .line: return "L"
        case .freehand: return "P"
        case .text: return "T"
        }
    }

    public var systemImage: String {
        switch self {
        case .select: return "cursorarrow"
        case .hand: return "hand.raised"
        case .rectangle: return "rectangle"
        case .roundedRectangle: return "rectangle.roundedtop"
        case .ellipse: return "circle"
        case .diamond: return "diamond"
        case .database: return "cylinder"
        case .stickyNote: return "note.text"
        case .frame: return "rectangle.dashed"
        case .mindMap: return "point.3.connected.trianglepath.dotted"
        case .table: return "tablecells"
        case .arrow: return "arrow.up.right"
        case .line: return "line.diagonal"
        case .freehand: return "scribble.variable"
        case .text: return "textformat"
        }
    }

    public var elementKind: ElementKind? {
        switch self {
        case .select, .hand: return nil
        case .rectangle: return .rectangle
        case .roundedRectangle: return .roundedRectangle
        case .ellipse: return .ellipse
        case .diamond: return .diamond
        case .database: return .database
        case .stickyNote: return .stickyNote
        case .frame: return .frame
        case .mindMap: return .mindMapNode
        case .table: return .table
        case .arrow: return .arrow
        case .line: return .line
        case .freehand: return .freehand
        case .text: return .text
        }
    }
}

public enum AlignmentAction: String, CaseIterable, Sendable {
    case left, centerHorizontal, right, top, centerVertical, bottom
}

public enum DistributeAxis: String, Sendable {
    case horizontal, vertical
}

public enum SidebarTab: String, CaseIterable, Sendable, Identifiable {
    case boards
    case shapes
    case skills

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .boards: return "画板"
        case .shapes: return "组件"
        case .skills: return "Skills"
        }
    }
}

@Observable
@MainActor
public final class BoardStore {
    public var document: BoardDocument
    public var currentFileURL: URL?
    public var activeTool: CanvasTool = .select
    public var selectedIDs: Set<UUID> = []
    public var editingElementID: UUID?
    /// One-shot trigger set by UI buttons (e.g. "编辑文字") so the AppKit canvas enters inline editing immediately.
    public var pendingInlineEditID: UUID?
    public var defaultFontSize: Double = 16.0
    public var defaultFontFamily: TextFontFamily = .auto
    public var defaultIsBold: Bool = false

    // Tool defaults for newly drawn shapes
    public var defaultStrokeColor: CanvasColor = .ink
    public var defaultFillColor: CanvasColor = .fillBlue
    public var defaultFillStyle: FillStyle = .hachure
    public var defaultStrokeWidth: Double = 2.0
    public var defaultStrokeStyle: StrokeStyleKind = .solid
    public var defaultRoughness: Double = 1.0
    public var defaultRouting: ConnectorRouting = .curved

    // Search state (in-board + cross-board incremental index)
    public var isSearchVisible: Bool = false
    public var searchQuery: String = "" {
        didSet { recomputeSearchMatches() }
    }
    public var searchCategoryFilter: SearchResultCategory = .all {
        didSet { recomputeSearchMatches() }
    }
    public var searchMatches: [UUID] = []
    public var activeSearchIndex: Int = 0
    public var searchHits: [SearchHit] = []
    public var crossBoardHits: [CrossBoardSearchHit] = []
    public private(set) var searchIndex = BoardSearchIndex()
    public var galleryFocusSearchToken: Int = 0

    // UI panels & AI / Skills state
    public var isGalleryVisible: Bool = false
    public var isCommandPaletteVisible: Bool = false
    public var isAISheetVisible: Bool = false
    public var isMermaidSheetVisible: Bool = false
    public var isInspectorVisible: Bool = false
    public var isSidebarVisible: Bool = true
    public var showMinimap: Bool = true
    public var sidebarTab: SidebarTab = .boards
    public var aiSettings: AISettings = .default
    public var skills: [DiagramSkill] = []
    public var activeSkillIDs: Set<String> = ["builtin-cloud-arch"]
    public var aiHistory: [AIGenerationRecord] = []
    public var isRunningQuickAI: Bool = false
    public var statusMessage: String?

    // Local workspace, folders & skills
    public let workspace: WorkspaceManager
    public let skillLibrary: SkillLibrary
    public var boards: [BoardSummary] = []
    public var folders: [BoardFolder] = []
    /// `nil` = 全部画板; `""` = 根目录未分组; `"A/B"` = 指定文件夹路径
    public var selectedFolderFilter: String? = nil
    public var showPinnedOnly: Bool = false

    // Internal clipboard for copy/paste elements
    private var clipboardElements: [CanvasElement] = []

    // Lightweight named Undo / Redo & Spatial Index
    private var history = HistoryManager(maxDepth: 100)
    public private(set) var spatialIndex = SpatialGridIndex()
    public private(set) var lastViewportSize: Size2D = Size2D(width: 1100, height: 720)
    public var canvasRevision: Int = 0

    public var canUndo: Bool { history.canUndo }
    public var canRedo: Bool { history.canRedo }
    public var undoActionName: String? { history.undoActionName }
    public var redoActionName: String? { history.redoActionName }

    public var selectedElements: [CanvasElement] {
        document.elements.filter { selectedIDs.contains($0.id) }
    }

    public var activeSkills: [DiagramSkill] {
        skills.filter { activeSkillIDs.contains($0.id) }
    }

    public var activeSearchElementID: UUID? {
        guard !searchMatches.isEmpty, searchMatches.indices.contains(activeSearchIndex) else { return nil }
        return searchMatches[activeSearchIndex]
    }

    public init(
        workspace: WorkspaceManager = WorkspaceManager(),
        skillLibrary: SkillLibrary = SkillLibrary(),
        loadInitialWorkspace: Bool = true
    ) {
        self.workspace = workspace
        self.skillLibrary = skillLibrary
        self.document = BoardDocument.sampleWelcomeBoard()
        loadPersistedAISettings()
        loadPersistedHistory()
        reloadSkills()
        if loadInitialWorkspace {
            refreshBoards()
            if let latest = boards.first, let loaded = try? workspace.load(from: latest.url) {
                self.document = loaded
                self.currentFileURL = latest.url
            } else {
                saveCurrentBoard(silent: true)
            }
            rebuildSearchIndexAsync()
        }
    }

    public func updateCanvasSize(_ size: Size2D) {
        guard size.width > 10 && size.height > 10 else { return }
        lastViewportSize = size
    }

    public var viewportCenterWorld: Point2D {
        document.viewport.worldPoint(from: Point2D(x: lastViewportSize.width / 2, y: lastViewportSize.height / 2))
    }

    // MARK: - Pages

    public func selectPage(_ pageID: UUID) {
        guard document.pages.contains(where: { $0.id == pageID }) else { return }
        document.activePageID = pageID
        selectedIDs.removeAll()
        editingElementID = nil
        recomputeSearchMatches()
        canvasRevision &+= 1
    }

    public func addPage(name: String? = nil) {
        pushUndoSnapshot()
        let pageName = name ?? "画布 \(document.pages.count + 1)"
        let page = BoardPage(name: pageName, viewport: ViewportState(offset: Point2D(x: 90, y: 40), zoom: 1.0))
        document.pages.append(page)
        document.activePageID = page.id
        selectedIDs.removeAll()
        bumpRevision()
        saveCurrentBoard(silent: true)
        statusMessage = "已新建分页「\(pageName)」"
    }

    public func renamePage(_ pageID: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = document.pages.firstIndex(where: { $0.id == pageID }) else { return }
        document.pages[idx].name = trimmed
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func duplicateActivePage() {
        pushUndoSnapshot()
        let current = document.pages[document.activePageIndex]
        let copy = BoardPage(
            name: "\(current.name) 副本",
            elements: current.elements,
            viewport: current.viewport
        )
        document.pages.append(copy)
        document.activePageID = copy.id
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func deletePage(_ pageID: UUID) {
        guard document.pages.count > 1, let idx = document.pages.firstIndex(where: { $0.id == pageID }) else { return }
        pushUndoSnapshot()
        document.pages.remove(at: idx)
        if document.activePageID == pageID {
            document.activePageID = document.pages[max(0, idx - 1)].id
        }
        selectedIDs.removeAll()
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    // MARK: - History & Mutations

    public func pushUndoSnapshot(actionName: String = "编辑") {
        history.record(document, actionName: actionName)
    }

    public func undo() {
        guard let name = history.undo(current: &document) else { return }
        selectedIDs = selectedIDs.filter { id in document.elements.contains { $0.id == id } }
        recomputeSearchMatches()
        bumpRevision()
        statusMessage = "已撤销：\(name)"
    }

    public func redo() {
        guard let name = history.redo(current: &document) else { return }
        recomputeSearchMatches()
        bumpRevision()
        statusMessage = "已重做：\(name)"
    }

    public func bumpRevision() {
        document.updatedAt = Date()
        spatialIndex.rebuild(from: document.elements)
        canvasRevision &+= 1
    }

    @discardableResult
    public func applyAIPatch(batch: CanvasPatchBatch, refMap: [String: UUID]) -> PatchApplyReport {
        pushUndoSnapshot(actionName: batch.summary ?? "AI 精准改图")
        let report = CanvasAIProtocol.apply(batch: batch, to: &document, initialRefMap: refMap)
        if !report.createdIDs.isEmpty {
            selectedIDs = Set(report.createdIDs)
        } else if !report.updatedIDs.isEmpty {
            selectedIDs = Set(report.updatedIDs)
        }
        recomputeSearchMatches()
        bumpRevision()
        saveCurrentBoard(silent: true)
        statusMessage = "✨ \(report.summary)（\(report.appliedCount) 项变更）"
        return report
    }

    public func copySemanticJSONSnapshot() {
        let json = CanvasAIProtocol.buildSnapshot(for: document).snapshot.toPrettyJSON()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(json, forType: .string)
        statusMessage = "已复制 AI 语义图 JSON（Token 优化格式）"
    }

    public func nextZIndex() -> Int {
        (document.elements.map(\.zIndex).max() ?? 0) + 1
    }

    public func selectElementExpandingGroup(_ id: UUID, additive: Bool) {
        var idsToSelect: Set<UUID> = [id]
        if let target = document.element(withID: id), let gid = target.groupID {
            for el in document.elements where el.groupID == gid {
                idsToSelect.insert(el.id)
            }
        }
        if additive {
            if idsToSelect.isSubset(of: selectedIDs) {
                selectedIDs.subtract(idsToSelect)
            } else {
                selectedIDs.formUnion(idsToSelect)
            }
        } else {
            selectedIDs = idsToSelect
        }
        canvasRevision &+= 1
    }

    public func addElement(_ element: CanvasElement, recordUndo: Bool = true, select: Bool = true) {
        if recordUndo { pushUndoSnapshot() }
        var item = element
        if item.zIndex == 0 {
            item.zIndex = nextZIndex()
        }
        document.elements.append(item)
        if select {
            selectedIDs = [item.id]
        }
        recomputeSearchMatches()
        bumpRevision()
    }

    public func addElements(_ newElements: [CanvasElement], replaceExisting: Bool = false) {
        guard !newElements.isEmpty else { return }
        pushUndoSnapshot()
        if replaceExisting {
            document.elements = newElements
        } else {
            document.elements.append(contentsOf: newElements)
        }
        selectedIDs = Set(newElements.map(\.id))
        recomputeSearchMatches()
        bumpRevision()
        zoomToFit(elements: newElements)
        saveCurrentBoard(silent: true)
    }

    public func insertTemplate(_ template: ShapeTemplate, at worldPoint: Point2D? = nil) {
        let center = worldPoint ?? viewportCenterWorld
        if template.kind == .mindMapNode {
            insertMindMap(at: center)
            return
        }
        if template.kind == .table {
            insertTable(at: center)
            return
        }
        let el = template.instantiate(at: center, renderStyle: document.renderStyle, zIndex: nextZIndex())
        addElement(el, recordUndo: true, select: true)
        saveCurrentBoard(silent: true)
        statusMessage = "已插入「\(template.name)」"
    }

    // MARK: - Mind Map Operations

    @discardableResult
    public func insertMindMap(
        at center: Point2D? = nil,
        rootTitle: String = "核心主题",
        branches: [String] = ["核心目标", "技术方案", "落地计划"],
        layoutStyle: MindMapLayoutStyle = .balanced
    ) -> UUID? {
        let target = center ?? viewportCenterWorld
        let nodes = MindMapLayoutEngine.createStarterMindMap(
            at: target,
            rootTitle: rootTitle,
            branches: branches,
            layoutStyle: layoutStyle,
            renderStyle: document.renderStyle,
            baseZIndex: nextZIndex()
        )
        guard let root = nodes.first else { return nil }
        pushUndoSnapshot()
        document.elements.append(contentsOf: nodes)
        selectedIDs = [root.id]
        recomputeSearchMatches()
        bumpRevision()
        saveCurrentBoard(silent: true)
        statusMessage = "已创建思维导图（按 Tab 添加子节点，⌘↩ 添加同级）"
        return root.id
    }

    @discardableResult
    public func addMindMapChild(to parentID: UUID, text: String = "子主题") -> UUID? {
        guard let parentIdx = document.elements.firstIndex(where: { $0.id == parentID && $0.kind == .mindMapNode }) else {
            return nil
        }
        pushUndoSnapshot()
        document.elements[parentIdx].isMindMapCollapsed = false
        let parent = document.elements[parentIdx]
        let rootID = MindMapLayoutEngine.rootID(for: parentID, in: document.elements)
        let newLevel = parent.mindMapLevel + 1

        let existingChildrenCount = document.elements.filter { $0.kind == .mindMapNode && $0.mindMapParentID == parentID }.count
        let colorPair: (stroke: CanvasColor, fill: CanvasColor)
        if parent.mindMapLevel == 0 {
            colorPair = MindMapLayoutEngine.branchPalette[existingChildrenCount % MindMapLayoutEngine.branchPalette.count]
        } else {
            colorPair = (parent.strokeColor, document.renderStyle == .architectural ? .fillWhite : parent.fillColor)
        }

        let child = CanvasElement(
            kind: .mindMapNode,
            frame: Rect2D(x: parent.frame.maxX + 70, y: parent.frame.minY, width: 130, height: 38),
            text: text,
            fontSize: newLevel == 1 ? 15 : 13.5,
            strokeColor: colorPair.stroke,
            fillColor: colorPair.fill,
            fillStyle: newLevel == 1 ? (document.renderStyle == .architectural ? .solid : .hachure) : .solid,
            strokeWidth: newLevel == 1 ? 2.0 : 1.6,
            roughness: document.renderStyle == .architectural ? 0 : 0.8,
            cornerRadius: newLevel == 1 ? 14 : 10,
            zIndex: nextZIndex(),
            tags: ["mindmap"],
            mindMapParentID: parentID,
            mindMapLevel: newLevel,
            mindMapLayout: parent.mindMapLayout ?? .balanced
        )
        document.elements.append(child)
        var els = document.elements
        MindMapLayoutEngine.layoutTree(rootID: rootID, in: &els)
        document.elements = els
        selectedIDs = [child.id]
        recomputeSearchMatches()
        bumpRevision()
        saveCurrentBoard(silent: true)
        return child.id
    }

    @discardableResult
    public func addMindMapSibling(of nodeID: UUID, text: String = "同级主题") -> UUID? {
        guard let node = document.element(withID: nodeID), node.kind == .mindMapNode else { return nil }
        if let parentID = node.mindMapParentID {
            return addMindMapChild(to: parentID, text: text)
        } else {
            // Root has no sibling -> add child instead
            return addMindMapChild(to: nodeID, text: text)
        }
    }

    public func toggleMindMapCollapse(nodeID: UUID) {
        guard let idx = document.elements.firstIndex(where: { $0.id == nodeID && $0.kind == .mindMapNode }) else { return }
        pushUndoSnapshot()
        document.elements[idx].isMindMapCollapsed.toggle()
        let rootID = MindMapLayoutEngine.rootID(for: nodeID, in: document.elements)
        var els = document.elements
        MindMapLayoutEngine.layoutTree(rootID: rootID, in: &els)
        document.elements = els
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func setMindMapLayout(_ style: MindMapLayoutStyle, for nodeID: UUID) {
        let rootID = MindMapLayoutEngine.rootID(for: nodeID, in: document.elements)
        guard let rootIdx = document.elements.firstIndex(where: { $0.id == rootID }) else { return }
        pushUndoSnapshot()
        document.elements[rootIdx].mindMapLayout = style
        var els = document.elements
        MindMapLayoutEngine.layoutTree(rootID: rootID, in: &els)
        document.elements = els
        bumpRevision()
        saveCurrentBoard(silent: true)
        statusMessage = "思维导图已切换为「\(style.chineseName)」"
    }

    public func relayoutMindMap(containing nodeID: UUID) {
        guard document.element(withID: nodeID)?.kind == .mindMapNode else { return }
        let rootID = MindMapLayoutEngine.rootID(for: nodeID, in: document.elements)
        var els = document.elements
        MindMapLayoutEngine.layoutTree(rootID: rootID, in: &els)
        document.elements = els
        bumpRevision()
    }

    public func exportMindMapMarkdown(containing nodeID: UUID) {
        let rootID = MindMapLayoutEngine.rootID(for: nodeID, in: document.elements)
        let md = MindMapLayoutEngine.toMarkdownOutline(rootID: rootID, in: document.elements)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        statusMessage = "已复制思维导图 Markdown 大纲"
    }

    // MARK: - Table Operations

    @discardableResult
    public func insertTable(at center: Point2D? = nil, data: TableData = TableData()) -> UUID {
        let target = center ?? viewportCenterWorld
        let width = max(340.0, min(720.0, Double(data.colCount) * 126.0))
        let height = max(140.0, min(520.0, Double(data.rowCount) * 44.0))
        let el = CanvasElement(
            kind: .table,
            frame: Rect2D(x: target.x - width / 2, y: target.y - height / 2, width: width, height: height),
            fontSize: 13.5,
            strokeColor: .ink,
            fillColor: .fillWhite,
            fillStyle: .solid,
            strokeWidth: 1.8,
            roughness: document.renderStyle == .architectural ? 0 : 0.75,
            cornerRadius: 10,
            zIndex: nextZIndex(),
            tags: ["table"],
            tableData: data
        )
        addElement(el, recordUndo: true, select: true)
        saveCurrentBoard(silent: true)
        statusMessage = "已插入表格（双击单元格编辑，Tab 切换下一格）"
        return el.id
    }

    public func updateTableCell(elementID: UUID, row: Int, col: Int, value: String) {
        guard let idx = document.elements.firstIndex(where: { $0.id == elementID && $0.kind == .table }) else { return }
        var table = document.elements[idx].tableData ?? TableData()
        guard table.cell(row: row, col: col) != value else { return }
        pushUndoSnapshot()
        table.setCell(row: row, col: col, value: value)
        document.elements[idx].tableData = table
        recomputeSearchMatches()
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func addTableRow(elementID: UUID) {
        guard let idx = document.elements.firstIndex(where: { $0.id == elementID && $0.kind == .table }) else { return }
        pushUndoSnapshot()
        var table = document.elements[idx].tableData ?? TableData()
        let oldRows = max(table.rowCount, 1)
        let rowH = document.elements[idx].frame.height / Double(oldRows)
        table.addRow()
        document.elements[idx].tableData = table
        document.elements[idx].frame.height += max(rowH, 38)
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func removeTableRow(elementID: UUID) {
        guard let idx = document.elements.firstIndex(where: { $0.id == elementID && $0.kind == .table }) else { return }
        var table = document.elements[idx].tableData ?? TableData()
        guard table.rowCount > 1 else { return }
        pushUndoSnapshot()
        let rowH = document.elements[idx].frame.height / Double(table.rowCount)
        table.removeLastRow()
        document.elements[idx].tableData = table
        document.elements[idx].frame.height = max(72, document.elements[idx].frame.height - rowH)
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func addTableColumn(elementID: UUID) {
        guard let idx = document.elements.firstIndex(where: { $0.id == elementID && $0.kind == .table }) else { return }
        pushUndoSnapshot()
        var table = document.elements[idx].tableData ?? TableData()
        let oldCols = max(table.colCount, 1)
        let colW = document.elements[idx].frame.width / Double(oldCols)
        table.addColumn()
        document.elements[idx].tableData = table
        document.elements[idx].frame.width += max(colW, 110)
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func removeTableColumn(elementID: UUID) {
        guard let idx = document.elements.firstIndex(where: { $0.id == elementID && $0.kind == .table }) else { return }
        var table = document.elements[idx].tableData ?? TableData()
        guard table.colCount > 1 else { return }
        pushUndoSnapshot()
        let colW = document.elements[idx].frame.width / Double(table.colCount)
        table.removeLastColumn()
        document.elements[idx].tableData = table
        document.elements[idx].frame.width = max(160, document.elements[idx].frame.width - colW)
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func exportTableMarkdown(elementID: UUID) {
        guard let table = document.element(withID: elementID)?.tableData else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(table.toMarkdown(), forType: .string)
        statusMessage = "已复制 Markdown 表格到剪贴板"
    }

    public func insertImage(data: Data, size: Size2D? = nil, at worldPoint: Point2D? = nil) {
        let center = worldPoint ?? viewportCenterWorld
        var finalSize = size ?? Size2D(width: 360, height: 240)
        var pxW: Int?
        var pxH: Int?
        if let nsImg = NSImage(data: data), nsImg.size.width > 0 {
            pxW = Int(nsImg.size.width)
            pxH = Int(nsImg.size.height)
            if size == nil {
                let maxSide = 440.0
                let scale = min(maxSide / Double(nsImg.size.width), maxSide / Double(nsImg.size.height), 1.0)
                finalSize = Size2D(width: Double(nsImg.size.width) * scale, height: Double(nsImg.size.height) * scale)
            }
        }
        let assetID = document.registerAsset(data: data, mimeType: "image/png", pixelWidth: pxW, pixelHeight: pxH)
        let el = CanvasElement(
            kind: .image,
            frame: Rect2D(
                x: center.x - finalSize.width / 2,
                y: center.y - finalSize.height / 2,
                width: finalSize.width,
                height: finalSize.height
            ),
            strokeColor: .slate,
            fillColor: .clear,
            strokeWidth: 1.0,
            roughness: 0,
            zIndex: nextZIndex(),
            tags: ["image"],
            assetID: assetID
        )
        addElement(el, recordUndo: true, select: true)
        saveCurrentBoard(silent: true)
        statusMessage = "已插入图片（资产库已去重存储）"
    }

    public func updateElement(id: UUID, recordUndo: Bool = false, _ mutate: (inout CanvasElement) -> Void) {
        guard let idx = document.elements.firstIndex(where: { $0.id == id }) else { return }
        if recordUndo { pushUndoSnapshot() }
        mutate(&document.elements[idx])
        recomputeSearchMatches()
        bumpRevision()
    }

    public func updateSelectedElements(recordUndo: Bool = true, _ mutate: (inout CanvasElement) -> Void) {
        guard !selectedIDs.isEmpty else { return }
        if recordUndo { pushUndoSnapshot() }
        for idx in document.elements.indices where selectedIDs.contains(document.elements[idx].id) {
            mutate(&document.elements[idx])
        }
        recomputeSearchMatches()
        bumpRevision()
    }

    public func requestInlineEdit(for elementID: UUID) {
        selectedIDs = [elementID]
        pendingInlineEditID = elementID
        canvasRevision &+= 1
    }

    public func adjustSelectedFontSize(by delta: Double) {
        guard !selectedIDs.isEmpty else {
            defaultFontSize = max(10, min(72, defaultFontSize + delta))
            return
        }
        updateSelectedElements(recordUndo: true) { el in
            el.fontSize = max(10, min(72, el.fontSize + delta))
        }
        if let first = selectedElements.first {
            defaultFontSize = first.fontSize
            if first.kind == .mindMapNode {
                relayoutMindMap(containing: first.id)
            }
        }
        saveCurrentBoard(silent: true)
    }

    public func setSelectedFontSize(_ size: Double) {
        let clamped = max(10, min(72, size))
        defaultFontSize = clamped
        guard !selectedIDs.isEmpty else { return }
        updateSelectedElements(recordUndo: true) { el in
            el.fontSize = clamped
        }
        if let first = selectedElements.first, first.kind == .mindMapNode {
            relayoutMindMap(containing: first.id)
        }
        saveCurrentBoard(silent: true)
    }

    public func toggleSelectedBold() {
        guard !selectedIDs.isEmpty else {
            defaultIsBold.toggle()
            return
        }
        let nextBold = !(selectedElements.first?.isBold ?? false)
        defaultIsBold = nextBold
        updateSelectedElements(recordUndo: true) { el in
            el.isBold = nextBold
        }
        saveCurrentBoard(silent: true)
    }

    public func insertTextBox(at worldPoint: Point2D? = nil) {
        let center = worldPoint ?? viewportCenterWorld
        let el = CanvasElement(
            kind: .text,
            frame: Rect2D(x: center.x - 110, y: center.y - 22, width: 220, height: 44),
            text: "",
            fontSize: max(defaultFontSize, 18),
            isBold: defaultIsBold,
            fontFamily: defaultFontFamily,
            textAlignment: .left,
            strokeColor: defaultStrokeColor,
            fillColor: .clear,
            zIndex: nextZIndex()
        )
        addElement(el, recordUndo: true, select: true)
        activeTool = .select
        requestInlineEdit(for: el.id)
    }

    public func deleteSelectedElements() {
        guard !selectedIDs.isEmpty else { return }
        pushUndoSnapshot()
        var removing = selectedIDs
        var affectedMindMapRoots = Set<UUID>()
        for id in selectedIDs {
            if let el = document.element(withID: id), el.kind == .mindMapNode {
                let root = MindMapLayoutEngine.rootID(for: id, in: document.elements)
                if !removing.contains(root) { affectedMindMapRoots.insert(root) }
                removing.formUnion(MindMapLayoutEngine.descendantIDs(of: id, in: document.elements, includeSelf: true))
            }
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
        for root in affectedMindMapRoots {
            var els = document.elements
            MindMapLayoutEngine.layoutTree(rootID: root, in: &els)
            document.elements = els
        }
        selectedIDs.removeAll()
        editingElementID = nil
        recomputeSearchMatches()
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    // MARK: - Copy / Paste / Duplicate / Group / Lock

    public func copySelectedElements() {
        let targets = selectedElements
        guard !targets.isEmpty else { return }
        clipboardElements = targets
        if let data = try? JSONEncoder().encode(targets), let str = String(data: data, encoding: .utf8) {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(str, forType: NSPasteboard.PasteboardType("app.noda.elements"))
        }
        statusMessage = "已复制 \(targets.count) 个元素"
    }

    public func pasteFromClipboard(at worldPoint: Point2D? = nil) {
        let pb = NSPasteboard.general

        // 1. Check Noda elements on pasteboard or internal clipboard
        if let raw = pb.string(forType: NSPasteboard.PasteboardType("app.noda.elements")),
           let data = raw.data(using: .utf8),
           let decoded = try? JSONDecoder().decode([CanvasElement].self, from: data),
           !decoded.isEmpty {
            pasteClonedElements(decoded, offset: 30)
            return
        }

        // 2. Check PNG / TIFF / Image on system clipboard (screenshots!)
        if let pngData = pb.data(forType: .png) {
            insertImage(data: pngData, at: worldPoint)
            return
        }
        if let tiffData = pb.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]) {
            insertImage(data: pngData, at: worldPoint)
            return
        }

        // 3. Check plain text, Markdown table, Mind Map outline, or Mermaid snippet on clipboard
        if let text = pb.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            if let mdTable = TableData.fromMarkdown(text) {
                insertTable(at: worldPoint, data: mdTable)
                statusMessage = "已从剪贴板解析 Markdown 表格 (\(mdTable.rowCount)×\(mdTable.colCount))"
                return
            }
            if text.lowercased().hasPrefix("flowchart ") || text.lowercased().hasPrefix("graph ") || text.lowercased().hasPrefix("mindmap") || text.contains("```mermaid") {
                let els = MermaidEngine.generateElements(
                    from: text,
                    origin: worldPoint ?? viewportCenterWorld,
                    baseZIndex: nextZIndex(),
                    renderStyle: document.renderStyle
                )
                if !els.isEmpty {
                    addElements(els, replaceExisting: false)
                    statusMessage = "已从剪贴板生成 \(els.count) 个元素"
                    return
                }
            }
            if !clipboardElements.isEmpty {
                pasteClonedElements(clipboardElements, offset: 30)
                return
            }
            let center = worldPoint ?? viewportCenterWorld
            let note = CanvasElement(
                kind: .stickyNote,
                frame: Rect2D(x: center.x - 100, y: center.y - 60, width: 220, height: 120),
                text: text,
                fontSize: 14,
                strokeColor: .amber,
                fillColor: .fillYellow,
                fillStyle: .solid,
                zIndex: nextZIndex()
            )
            addElement(note)
            return
        }

        if !clipboardElements.isEmpty {
            pasteClonedElements(clipboardElements, offset: 30)
        }
    }

    public func copyCanvasAsPNG() {
        guard let data = CanvasRenderer.renderPNGData(for: document, scale: 2.0, systemDarkMode: false) else {
            statusMessage = "导出图片失败"
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(data, forType: .png)
        statusMessage = "已复制 2× 高清 PNG 到剪贴板"
    }

    public func duplicateSelectedElements() {
        let targets = selectedElements
        guard !targets.isEmpty else { return }
        pasteClonedElements(targets, offset: 28)
    }

    /// Used by Option+Drag to clone elements at zero offset right before dragging them.
    public func duplicateSelectedElementsInPlace() {
        let targets = selectedElements
        guard !targets.isEmpty else { return }
        pasteClonedElements(targets, offset: 0)
    }

    private func pasteClonedElements(_ targets: [CanvasElement], offset: Double) {
        pushUndoSnapshot()
        var idMap: [UUID: UUID] = [:]
        var groupMap: [UUID: UUID] = [:]
        for item in targets {
            idMap[item.id] = UUID()
            for g in item.groupIDs where groupMap[g] == nil {
                groupMap[g] = UUID()
            }
        }

        var z = nextZIndex()
        var clones: [CanvasElement] = []
        for var item in targets {
            item.id = idMap[item.id] ?? UUID()
            item.seed = UInt64.random(in: 1...UInt64.max)
            item.zIndex = z
            item.isLocked = false
            item.groupIDs = item.groupIDs.compactMap { groupMap[$0] }
            if let pid = item.parentID {
                item.parentID = idMap[pid]
            }
            z += 1
            item.translate(dx: offset, dy: offset)
            if let sb = item.startBinding, let mapped = idMap[sb.elementID] {
                item.startBinding = ElementBinding(elementID: mapped, anchor: sb.anchor)
            } else {
                item.startBinding = nil
            }
            if let eb = item.endBinding, let mapped = idMap[eb.elementID] {
                item.endBinding = ElementBinding(elementID: mapped, anchor: eb.anchor)
            } else {
                item.endBinding = nil
            }
            clones.append(item)
        }
        document.elements.append(contentsOf: clones)
        selectedIDs = Set(clones.map(\.id))
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    public func groupSelectedElements() {
        guard selectedIDs.count >= 2 else { return }
        let gid = UUID()
        updateSelectedElements(recordUndo: true) { $0.groupIDs.append(gid) }
        statusMessage = "已组合 \(selectedIDs.count) 个元素"
    }

    public func ungroupSelectedElements() {
        guard !selectedIDs.isEmpty else { return }
        updateSelectedElements(recordUndo: true) {
            if !$0.groupIDs.isEmpty {
                $0.groupIDs.removeLast()
            }
        }
        statusMessage = "已取消组合"
    }

    public func toggleLockSelectedElements() {
        guard !selectedIDs.isEmpty else { return }
        let shouldLock = selectedElements.contains { !$0.isLocked }
        updateSelectedElements(recordUndo: true) { $0.isLocked = shouldLock }
        statusMessage = shouldLock ? "已锁定选中元素" : "已解锁选中元素"
    }

    public func selectAll() {
        selectedIDs = Set(document.elements.map(\.id))
        bumpRevision()
    }

    public func bringSelectedToFront() {
        guard !selectedIDs.isEmpty else { return }
        pushUndoSnapshot()
        var z = nextZIndex()
        for idx in document.elements.indices where selectedIDs.contains(document.elements[idx].id) {
            document.elements[idx].zIndex = z
            z += 1
        }
        bumpRevision()
    }

    public func sendSelectedToBack() {
        guard !selectedIDs.isEmpty else { return }
        pushUndoSnapshot()
        var z = (document.elements.map(\.zIndex).min() ?? 0) - selectedIDs.count - 1
        for idx in document.elements.indices where selectedIDs.contains(document.elements[idx].id) {
            document.elements[idx].zIndex = z
            z += 1
        }
        bumpRevision()
    }

    public func alignSelected(_ action: AlignmentAction) {
        let targets = selectedElements.filter { !$0.kind.isConnector }
        guard targets.count >= 2 else { return }
        let boxes = targets.map(\.boundingBox)
        guard let first = boxes.first else { return }
        let union = boxes.dropFirst().reduce(first) { $0.union($1) }

        pushUndoSnapshot()
        for idx in document.elements.indices where selectedIDs.contains(document.elements[idx].id) && !document.elements[idx].kind.isConnector {
            let box = document.elements[idx].boundingBox
            switch action {
            case .left: document.elements[idx].translate(dx: union.minX - box.minX, dy: 0)
            case .centerHorizontal: document.elements[idx].translate(dx: union.midX - box.midX, dy: 0)
            case .right: document.elements[idx].translate(dx: union.maxX - box.maxX, dy: 0)
            case .top: document.elements[idx].translate(dx: 0, dy: union.minY - box.minY)
            case .centerVertical: document.elements[idx].translate(dx: 0, dy: union.midY - box.midY)
            case .bottom: document.elements[idx].translate(dx: 0, dy: union.maxY - box.maxY)
            }
        }
        bumpRevision()
    }

    public func distributeSelected(_ axis: DistributeAxis) {
        let targets = selectedElements.filter { !$0.kind.isConnector }
        guard targets.count >= 3 else { return }
        pushUndoSnapshot()

        if axis == .horizontal {
            let sorted = targets.sorted { $0.frame.midX < $1.frame.midX }
            guard let first = sorted.first, let last = sorted.last else { return }
            let span = last.frame.midX - first.frame.midX
            let step = span / Double(sorted.count - 1)
            for (i, item) in sorted.enumerated() {
                let targetMidX = first.frame.midX + Double(i) * step
                if let idx = document.elements.firstIndex(where: { $0.id == item.id }) {
                    document.elements[idx].translate(dx: targetMidX - item.frame.midX, dy: 0)
                }
            }
        } else {
            let sorted = targets.sorted { $0.frame.midY < $1.frame.midY }
            guard let first = sorted.first, let last = sorted.last else { return }
            let span = last.frame.midY - first.frame.midY
            let step = span / Double(sorted.count - 1)
            for (i, item) in sorted.enumerated() {
                let targetMidY = first.frame.midY + Double(i) * step
                if let idx = document.elements.firstIndex(where: { $0.id == item.id }) {
                    document.elements[idx].translate(dx: 0, dy: targetMidY - item.frame.midY)
                }
            }
        }
        bumpRevision()
    }

    public func autoLayoutCurrentPage() {
        let mermaid = MermaidEngine.export(document: document)
        let laidOut = MermaidEngine.generateElements(
            from: mermaid,
            origin: Point2D(x: 80, y: 80),
            baseZIndex: 1,
            renderStyle: document.renderStyle
        )
        guard !laidOut.isEmpty else { return }
        addElements(laidOut, replaceExisting: true)
        statusMessage = "已自动整齐重排当前画布"
    }

    public func setRenderStyle(_ style: RenderStyle) {
        guard document.renderStyle != style else { return }
        pushUndoSnapshot()
        document.renderStyle = style
        for idx in document.elements.indices {
            if style == .architectural {
                document.elements[idx].roughness = 0.0
                if document.elements[idx].kind.isConnector && document.elements[idx].routing == .curved {
                    document.elements[idx].routing = .orthogonal
                }
            } else {
                document.elements[idx].roughness = 1.0
                if document.elements[idx].kind.isConnector && document.elements[idx].routing == .orthogonal {
                    document.elements[idx].routing = .curved
                }
            }
        }
        defaultRoughness = style == .architectural ? 0.0 : 1.0
        defaultRouting = style == .architectural ? .orthogonal : .curved
        bumpRevision()
        statusMessage = "已切换为\(style.chineseName)"
    }

    public func setThemePreset(_ preset: CanvasThemePreset) {
        document.themePreset = preset
        if preset == .blueprint {
            document.background = .grid
            document.gridOpacity = 0.22
        } else if preset == .paper && document.background == .plain {
            document.background = .dots
        }
        bumpRevision()
        saveCurrentBoard(silent: true)
    }

    // MARK: - Skills & Quick AI Canvas Workflows

    public func reloadSkills() {
        skills = skillLibrary.loadAllSkills()
    }

    public func toggleSkill(_ id: String) {
        if activeSkillIDs.contains(id) {
            activeSkillIDs.remove(id)
        } else {
            activeSkillIDs.insert(id)
        }
    }

    public func saveCustomSkill(_ skill: DiagramSkill) {
        do {
            _ = try skillLibrary.saveSkill(skill)
            reloadSkills()
            activeSkillIDs.insert(skill.id)
            statusMessage = "已保存 Skill「\(skill.name)」"
        } catch {
            statusMessage = "保存 Skill 失败：\(error.localizedDescription)"
        }
    }

    public func deleteCustomSkill(_ skill: DiagramSkill) {
        do {
            try skillLibrary.deleteSkill(skill)
            activeSkillIDs.remove(skill.id)
            reloadSkills()
            statusMessage = "已删除 Skill「\(skill.name)」"
        } catch {
            statusMessage = "删除失败：\(error.localizedDescription)"
        }
    }

    public func importSkillFile(from url: URL) {
        do {
            let imported = try skillLibrary.importSkillFile(from: url)
            reloadSkills()
            activeSkillIDs.insert(imported.id)
            statusMessage = "已导入 Skill「\(imported.name)」"
        } catch {
            statusMessage = "导入 Skill 失败：\(error.localizedDescription)"
        }
    }

    public func recordAIHistory(prompt: String, provider: String, mermaid: String) {
        let entry = AIGenerationRecord(
            prompt: prompt,
            skillNames: activeSkills.map(\.name),
            provider: provider,
            mermaidCode: mermaid
        )
        aiHistory.insert(entry, at: 0)
        if aiHistory.count > 25 { aiHistory = Array(aiHistory.prefix(25)) }
        persistHistory()
    }

    public func aiExplainBoardToStickyNote() {
        guard !isRunningQuickAI else { return }
        isRunningQuickAI = true
        statusMessage = "AI 正在总结当前画布…"
        let mermaid = MermaidEngine.export(document: document)
        let settings = aiSettings

        Task {
            defer { isRunningQuickAI = false }
            do {
                let summary = try await AIDiagramService.explainDiagram(mermaid: mermaid, settings: settings)
                let origin: Point2D
                if let b = document.contentBounds {
                    origin = Point2D(x: b.maxX + 60, y: b.minY)
                } else {
                    origin = viewportCenterWorld
                }
                let note = CanvasElement(
                    kind: .stickyNote,
                    frame: Rect2D(x: origin.x, y: origin.y, width: 280, height: 190),
                    text: "AI 图表总结\n\(summary)",
                    fontSize: 13,
                    strokeColor: .purple,
                    fillColor: .fillPurple,
                    fillStyle: .solid,
                    zIndex: nextZIndex(),
                    tags: ["ai-summary"]
                )
                addElement(note)
                centerOn(elementID: note.id)
                saveCurrentBoard(silent: true)
                statusMessage = "已生成 AI 总结便签"
            } catch {
                statusMessage = "AI 总结失败：\(error.localizedDescription)"
            }
        }
    }

    public func aiExpandSelectedNode() {
        guard !isRunningQuickAI, let target = selectedElements.first, !target.text.isEmpty else {
            statusMessage = "请先选中一个带文字的节点"
            return
        }
        isRunningQuickAI = true
        statusMessage = "AI 正在拆解「\(target.text.replacingOccurrences(of: "\n", with: " "))」…"
        let mermaid = MermaidEngine.export(document: document)
        let skillsToUse = activeSkills
        let settings = aiSettings

        Task {
            defer { isRunningQuickAI = false }
            do {
                let result = try await AIDiagramService.expandNode(
                    nodeLabel: target.text,
                    contextMermaid: mermaid,
                    activeSkills: skillsToUse,
                    settings: settings
                )
                let origin = Point2D(x: target.boundingBox.maxX + 110, y: target.boundingBox.minY)
                let newEls = MermaidEngine.generateElements(
                    from: result.mermaidCode,
                    origin: origin,
                    baseZIndex: nextZIndex(),
                    renderStyle: document.renderStyle
                )
                if !newEls.isEmpty {
                    addElements(newEls, replaceExisting: false)
                    recordAIHistory(prompt: "扩写节点：\(target.text)", provider: result.providerUsed, mermaid: result.mermaidCode)
                    statusMessage = "已拆解并插入 \(newEls.count) 个子节点"
                }
            } catch {
                statusMessage = "AI 拆解失败：\(error.localizedDescription)"
            }
        }
    }

    // MARK: - Viewport Controls

    public func zoom(by factor: Double, around screenPoint: Point2D? = nil) {
        let center = screenPoint ?? Point2D(x: lastViewportSize.width / 2, y: lastViewportSize.height / 2)
        let worldBefore = document.viewport.worldPoint(from: center)
        let newZoom = max(0.15, min(document.viewport.zoom * factor, 6.0))
        document.viewport.zoom = newZoom
        document.viewport.offset = Point2D(
            x: center.x - worldBefore.x * newZoom,
            y: center.y - worldBefore.y * newZoom
        )
        canvasRevision &+= 1
    }

    public func resetZoom() {
        document.viewport = ViewportState(offset: Point2D(x: 90, y: 40), zoom: 1.0)
        canvasRevision &+= 1
    }

    public func pan(dx: Double, dy: Double) {
        document.viewport.offset.x += dx
        document.viewport.offset.y += dy
        canvasRevision &+= 1
    }

    public func centerOn(worldPoint: Point2D) {
        let zoom = document.viewport.zoom
        document.viewport.offset = Point2D(
            x: lastViewportSize.width / 2 - worldPoint.x * zoom,
            y: lastViewportSize.height / 2 - worldPoint.y * zoom
        )
        canvasRevision &+= 1
    }

    public func centerOn(elementID: UUID) {
        guard let el = document.element(withID: elementID) else { return }
        let box = el.boundingBox
        let targetZoom = max(document.viewport.zoom, 0.9)
        document.viewport.zoom = targetZoom
        document.viewport.offset = Point2D(
            x: lastViewportSize.width / 2 - box.midX * targetZoom,
            y: lastViewportSize.height / 2 - box.midY * targetZoom
        )
        selectedIDs = [elementID]
        canvasRevision &+= 1
    }

    public func zoomToFit(elements subset: [CanvasElement]? = nil) {
        let list = subset ?? document.elements
        guard let first = list.first else {
            resetZoom()
            return
        }
        let bounds = list.dropFirst().reduce(first.boundingBox) { $0.union($1.boundingBox) }
        let pad = 110.0
        let availW = max(lastViewportSize.width - pad * 2, 240)
        let availH = max(lastViewportSize.height - pad * 2, 240)
        let zoomX = availW / max(bounds.width, 60)
        let zoomY = availH / max(bounds.height, 60)
        let targetZoom = max(0.2, min(min(zoomX, zoomY), 1.35))
        document.viewport.zoom = targetZoom
        document.viewport.offset = Point2D(
            x: lastViewportSize.width / 2 - bounds.midX * targetZoom,
            y: lastViewportSize.height / 2 - bounds.midY * targetZoom
        )
        canvasRevision &+= 1
    }

    // MARK: - Search (Incremental In-Memory Index + Pinyin + Ranking + Gallery)

    public func rebuildSearchIndexAsync() {
        let ws = workspace
        Task.detached(priority: .utility) {
            let built = BoardSearchIndex.build(from: ws)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.searchIndex = built
                if let url = self.currentFileURL {
                    self.searchIndex.upsert(
                        document: self.document,
                        url: url,
                        folderPath: self.workspace.relativeFolderPath(forFile: url)
                    )
                }
                if !self.searchQuery.isEmpty {
                    self.recomputeSearchMatches()
                }
            }
        }
    }

    public func gallerySearchMatches(for query: String) -> [URL: SearchHit] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }
        if let url = currentFileURL {
            searchIndex.upsert(
                document: document,
                url: url,
                folderPath: workspace.relativeFolderPath(forFile: url)
            )
        }
        return searchIndex.bestHitPerBoard(for: trimmed)
    }

    public func recomputeSearchMatches() {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else {
            searchMatches = []
            searchHits = []
            crossBoardHits = []
            activeSearchIndex = 0
            canvasRevision &+= 1
            return
        }

        // Keep active board live in index (even for unsaved in-memory edits!)
        let activeURL = currentFileURL ?? workspace.defaultURL(for: document)
        let activeFolder = currentFileURL.map { workspace.relativeFolderPath(forFile: $0) } ?? ""
        searchIndex.upsert(document: document, url: activeURL, folderPath: activeFolder)

        // 1. Ranked matches in current active page (zero disk I/O!)
        let pageHits = searchIndex.search(
            query: q,
            category: searchCategoryFilter,
            onlyBoardURL: activeURL,
            onlyPageID: document.activePageID,
            limit: 200
        )
        searchMatches = pageHits.compactMap(\.elementID)

        if activeSearchIndex >= searchMatches.count {
            activeSearchIndex = 0
        }

        // 2. Ranked matches across ALL local boards in memory (< 2ms!)
        let globalHits = searchIndex.search(query: q, category: searchCategoryFilter, limit: 40)
        searchHits = globalHits
        crossBoardHits = globalHits.map { h in
            CrossBoardSearchHit(
                boardTitle: h.boardTitle,
                boardURL: h.boardURL,
                pageID: h.pageID,
                pageName: h.pageName,
                elementID: h.elementID,
                snippet: h.snippet,
                elementKind: h.elementKind
            )
        }
        canvasRevision &+= 1
    }

    public func focusNextSearchMatch() {
        guard !searchMatches.isEmpty else { return }
        activeSearchIndex = (activeSearchIndex + 1) % searchMatches.count
        centerOn(elementID: searchMatches[activeSearchIndex])
    }

    public func focusPreviousSearchMatch() {
        guard !searchMatches.isEmpty else { return }
        activeSearchIndex = (activeSearchIndex - 1 + searchMatches.count) % searchMatches.count
        centerOn(elementID: searchMatches[activeSearchIndex])
    }

    // MARK: - Workspace, Folders & File Persistence

    public func refreshBoards() {
        boards = workspace.listBoards()
        folders = workspace.listFolders()
    }

    public func createFolder(name: String, parentPath: String = "") {
        do {
            _ = try workspace.createFolder(name: name, parentRelativePath: parentPath)
            refreshBoards()
            statusMessage = "已新建文件夹「\(name)」"
        } catch {
            statusMessage = "创建文件夹失败：\(error.localizedDescription)"
        }
    }

    public func renameFolder(_ folder: BoardFolder, to newName: String) {
        do {
            let newURL = try workspace.renameFolder(at: folder.url, to: newName)
            if let cur = currentFileURL, cur.path.hasPrefix(folder.url.path) {
                let suffix = String(cur.path.dropFirst(folder.url.path.count))
                currentFileURL = URL(fileURLWithPath: newURL.path + suffix)
            }
            refreshBoards()
            rebuildSearchIndexAsync()
            statusMessage = "已重命名文件夹为「\(newName)」"
        } catch {
            statusMessage = "重命名失败：\(error.localizedDescription)"
        }
    }

    public func deleteFolder(_ folder: BoardFolder) {
        do {
            try workspace.deleteFolder(at: folder.url)
            if selectedFolderFilter == folder.relativePath {
                selectedFolderFilter = nil
            }
            refreshBoards()
            rebuildSearchIndexAsync()
            statusMessage = "已删除文件夹「\(folder.name)」"
        } catch {
            statusMessage = "删除文件夹失败：\(error.localizedDescription)"
        }
    }

    public func moveBoard(_ summary: BoardSummary, toFolder folderPath: String) {
        do {
            let newURL = try workspace.moveBoard(from: summary.url, toFolderRelativePath: folderPath)
            searchIndex.remove(boardURL: summary.url)
            SpotlightIndexer.removeBoard(at: summary.url)
            if let movedDoc = try? workspace.load(from: newURL) {
                searchIndex.upsert(document: movedDoc, url: newURL, folderPath: folderPath)
                SpotlightIndexer.indexBoard(document: movedDoc, url: newURL, folderPath: folderPath)
            }
            if currentFileURL?.standardizedFileURL == summary.url.standardizedFileURL {
                currentFileURL = newURL
            }
            refreshBoards()
            let destName = folderPath.isEmpty ? "根目录" : folderPath
            statusMessage = "已移动「\(summary.title)」到 \(destName)"
        } catch {
            statusMessage = "移动失败：\(error.localizedDescription)"
        }
    }

    public func duplicateBoard(_ summary: BoardSummary) {
        do {
            let newURL = try workspace.duplicateBoard(at: summary.url)
            if let dupDoc = try? workspace.load(from: newURL) {
                let rel = workspace.relativeFolderPath(forFile: newURL)
                searchIndex.upsert(document: dupDoc, url: newURL, folderPath: rel)
                SpotlightIndexer.indexBoard(document: dupDoc, url: newURL, folderPath: rel)
            }
            refreshBoards()
            statusMessage = "已创建「\(summary.title)」副本"
        } catch {
            statusMessage = "复制失败：\(error.localizedDescription)"
        }
    }

    public func togglePinBoard(_ summary: BoardSummary) {
        do {
            var doc = try workspace.load(from: summary.url)
            let wasPinned: Bool
            if case .bool(let b) = doc.metadata["pinned"] { wasPinned = b } else { wasPinned = false }
            doc.metadata["pinned"] = .bool(!wasPinned)
            _ = try workspace.save(doc, to: summary.url)
            if currentFileURL?.standardizedFileURL == summary.url.standardizedFileURL {
                document.metadata["pinned"] = .bool(!wasPinned)
            }
            refreshBoards()
            statusMessage = !wasPinned ? "已置顶「\(summary.title)」" : "已取消置顶"
        } catch {
            statusMessage = "操作失败：\(error.localizedDescription)"
        }
    }

    public func createNewBoard(title: String = "未命名画板", inFolder folderPath: String? = nil, style: RenderStyle? = nil) {
        saveCurrentBoard(silent: true)
        history.clear()
        selectedIDs.removeAll()
        editingElementID = nil
        document = BoardDocument(
            title: title,
            renderStyle: style ?? document.renderStyle,
            background: document.background,
            themePreset: document.themePreset
        )
        let targetFolder = folderPath ?? selectedFolderFilter ?? ""
        currentFileURL = nil
        do {
            currentFileURL = try workspace.save(document, to: nil, inFolder: targetFolder)
        } catch {}
        isGalleryVisible = false
        refreshBoards()
        bumpRevision()
    }

    public func openBoard(at url: URL, pageID: UUID? = nil, focusElementID: UUID? = nil) {
        do {
            saveCurrentBoard(silent: true)
            var loaded = try workspace.load(from: url)
            if let pageID, loaded.pages.contains(where: { $0.id == pageID }) {
                loaded.activePageID = pageID
            }
            history.clear()
            selectedIDs.removeAll()
            editingElementID = nil
            document = loaded
            currentFileURL = url.pathExtension.lowercased() == BoardDocument.fileExtension ? url : nil
            isGalleryVisible = false
            recomputeSearchMatches()
            if let targetID = focusElementID {
                centerOn(elementID: targetID)
            } else {
                zoomToFit()
            }
            bumpRevision()
            statusMessage = "已打开「\(loaded.title)」"
        } catch {
            statusMessage = "打开失败：\(error.localizedDescription)"
        }
    }

    public func saveCurrentBoard(to explicitURL: URL? = nil, silent: Bool = false) {
        do {
            let savedURL = try workspace.save(document, to: explicitURL ?? currentFileURL)
            currentFileURL = savedURL
            let folderRel = workspace.relativeFolderPath(forFile: savedURL)
            searchIndex.upsert(document: document, url: savedURL, folderPath: folderRel)
            let docCopy = document
            Task.detached(priority: .utility) {
                SpotlightIndexer.indexBoard(document: docCopy, url: savedURL, folderPath: folderRel)
            }
            refreshBoards()
            if !silent {
                statusMessage = "已保存到 \(savedURL.lastPathComponent)"
            }
        } catch {
            if !silent {
                statusMessage = "保存失败：\(error.localizedDescription)"
            }
        }
    }

    public func deleteBoard(_ summary: BoardSummary) {
        try? workspace.deleteBoard(at: summary.url)
        searchIndex.remove(boardURL: summary.url)
        SpotlightIndexer.removeBoard(at: summary.url)
        refreshBoards()
        if currentFileURL == summary.url {
            if let next = boards.first {
                openBoard(at: next.url)
            } else {
                createNewBoard()
            }
        }
    }

    public func persistAISettings() {
        if let data = try? JSONEncoder().encode(aiSettings) {
            UserDefaults.standard.set(data, forKey: "noda.aiSettings.v2")
        }
    }

    private func loadPersistedAISettings() {
        if let data = UserDefaults.standard.data(forKey: "noda.aiSettings.v2"),
           let decoded = try? JSONDecoder().decode(AISettings.self, from: data) {
            aiSettings = decoded
        }
    }

    private func persistHistory() {
        if let data = try? JSONEncoder().encode(aiHistory) {
            UserDefaults.standard.set(data, forKey: "noda.aiHistory.v1")
        }
    }

    private func loadPersistedHistory() {
        if let data = UserDefaults.standard.data(forKey: "noda.aiHistory.v1"),
           let decoded = try? JSONDecoder().decode([AIGenerationRecord].self, from: data) {
            aiHistory = decoded
        }
    }
}
