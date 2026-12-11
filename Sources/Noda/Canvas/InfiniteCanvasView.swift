import AppKit
import NodaCore
import SwiftUI

struct InfiniteCanvasView: NSViewRepresentable {
    var store: BoardStore

    func makeNSView(context: Context) -> NodaCanvasNSView {
        NodaCanvasNSView(store: store)
    }

    func updateNSView(_ nsView: NodaCanvasNSView, context: Context) {
        _ = store.canvasRevision
        _ = store.selectedIDs
        _ = store.activeTool
        _ = store.searchMatches
        _ = store.activeSearchIndex
        _ = store.document.renderStyle
        _ = store.document.background
        _ = store.document.themePreset
        _ = store.document.activePageID
        _ = store.pendingInlineEditID
        nsView.store = store
        if let pending = store.pendingInlineEditID {
            store.pendingInlineEditID = nil
            nsView.triggerInlineEdit(for: pending)
        }
        nsView.syncInlineEditorTypography()
        nsView.needsDisplay = true
    }
}

@MainActor
final class NodaCanvasNSView: NSView, NSTextViewDelegate {
    var store: BoardStore

    private enum InteractionMode {
        case none
        case panning(lastScreen: CGPoint)
        case moving(lastWorld: Point2D, didPushUndo: Bool, clonedOnOption: Bool)
        case resizingSingle(elementID: UUID, handle: ResizeHandle, initialFrame: Rect2D, initialFontSize: Double, startWorld: Point2D)
        case resizingGroup(handle: ResizeHandle, initialUnion: Rect2D, initialFrames: [UUID: Rect2D], startWorld: Point2D)
        case rotating(elementID: UUID, center: Point2D, startAngle: Double, initialRotation: Double)
        case resizingTableColumn(elementID: UUID, dividerIndex: Int, initialWeights: [Double], startWorldX: Double)
        case draggingConnectorEnd(elementID: UUID, end: ConnectorEndpointHandle)
        case marquee(startWorld: Point2D, currentWorld: Point2D)
        case creating(draft: CanvasElement, startWorld: Point2D)
    }

    private var mode: InteractionMode = .none
    private var isSpaceHeld = false
    private var hoveredElementID: UUID?
    private var hoveredPort: (elementID: UUID, side: AnchorSide)?
    private var snapTargetBinding: ElementBinding?
    private var selectedTableCell: (elementID: UUID, row: Int, col: Int)?
    private var liveDimensionBadge: String?
    private var alignmentGuides: [AlignmentGuide] = []
    private var inlineEditorScrollView: NSScrollView?
    private var inlineTextView: NSTextView?
    private var editingElementID: UUID?
    private var editingTableCell: (row: Int, col: Int)?
    private var trackingArea: NSTrackingArea?
    private var lastRightClickWorld: Point2D = .zero
    private var commitObserver: NSObjectProtocol?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(store: BoardStore) {
        self.store = store
        super.init(frame: .zero)
        wantsLayer = true
        layer?.drawsAsynchronously = true
        registerForDraggedTypes([.fileURL, .png, .tiff])
        commitObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name("NodaCommitPendingEdits"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.commitInlineEditing()
            }
        }
    }

    isolated deinit {
        if let commitObserver {
            NotificationCenter.default.removeObserver(commitObserver)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        layer?.contentsScale = window?.backingScaleFactor ?? 2.0
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .activeInKeyWindow, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func layout() {
        super.layout()
        store.updateCanvasSize(Size2D(bounds.size))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let darkMode = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua

        var marqueeRect: Rect2D?
        var draftElement: CanvasElement?
        switch mode {
        case .marquee(let s, let c):
            marqueeRect = Rect2D(from: s, to: c)
        case .creating(let draft, _):
            draftElement = draft
        default:
            break
        }

        let overlay = CanvasRenderOverlay(
            selectedIDs: store.selectedIDs,
            highlightedSearchIDs: Set(store.searchMatches),
            activeSearchID: store.activeSearchElementID,
            hoveredID: hoveredElementID,
            hoveredPort: hoveredPort,
            snapTargetBinding: snapTargetBinding,
            editingElementID: editingElementID,
            editingTableCell: editingTableCell,
            selectedTableCell: selectedTableCell,
            liveDimensionBadge: liveDimensionBadge,
            marqueeRect: marqueeRect,
            alignmentGuides: alignmentGuides,
            draftElement: draftElement,
            darkMode: darkMode
        )

        CanvasRenderer.draw(
            document: store.document,
            in: ctx,
            viewSize: bounds.size,
            overlay: overlay
        )
    }

    // MARK: - Drag & Drop Images / Boards from Finder

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let dropScreen = convert(sender.draggingLocation, from: nil)
        let dropWorld = worldPoint(from: dropScreen)
        let pb = sender.draggingPasteboard

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: nil) as? [URL] {
            for url in urls {
                let ext = url.pathExtension.lowercased()
                if ["png", "jpg", "jpeg", "webp", "heic", "tiff", "gif"].contains(ext),
                   let raw = try? Data(contentsOf: url),
                   let img = NSImage(data: raw),
                   let tiff = img.tiffRepresentation,
                   let rep = NSBitmapImageRep(data: tiff),
                   let png = rep.representation(using: .png, properties: [:]) {
                    store.insertImage(data: png, at: dropWorld)
                    return true
                }
                if ext == "noda" || ext == "excalidraw" {
                    store.openBoard(at: url)
                    return true
                }
            }
        }
        if let png = pb.data(forType: .png) {
            store.insertImage(data: png, at: dropWorld)
            return true
        }
        return false
    }

    // MARK: - Right-Click Context Menu

    override func menu(for event: NSEvent) -> NSMenu? {
        let screen = screenPoint(from: event)
        let world = worldPoint(from: screen)
        lastRightClickWorld = world

        let tol = 8.0 / max(store.document.viewport.zoom, 0.25)
        let hit = CanvasGeometryEngine.hitTest(point: world, in: store.document, tolerance: tol)
        if let hit, !store.selectedIDs.contains(hit.id) {
            store.selectElementExpandingGroup(hit.id, additive: false)
            needsDisplay = true
        }

        let menu = NSMenu()
        if !store.selectedIDs.isEmpty {
            if store.selectedIDs.count == 1, let id = store.selectedIDs.first, let el = store.document.element(withID: id) {
                if el.kind == .mindMapNode {
                    addMenuItem(menu, "＋ 添加子节点 (Tab)", #selector(contextMindMapAddChild))
                    addMenuItem(menu, "＋ 添加同级节点 (⌘↩)", #selector(contextMindMapAddSibling))
                    addMenuItem(menu, el.isMindMapCollapsed ? "展开分支" : "收起分支", #selector(contextMindMapToggleCollapse))
                    addMenuItem(menu, "复制导图为 Markdown 大纲", #selector(contextMindMapExportMD))
                    menu.addItem(.separator())
                } else if el.kind == .table {
                    addMenuItem(menu, "＋ 添加行", #selector(contextTableAddRow))
                    addMenuItem(menu, "＋ 添加列", #selector(contextTableAddCol))
                    addMenuItem(menu, "复制为 Markdown 表格", #selector(contextTableExportMD))
                    menu.addItem(.separator())
                }

                if el.kind != .image && el.kind != .table {
                    addMenuItem(menu, "编辑文字", #selector(contextEditText))
                }
                if !el.text.isEmpty {
                    addMenuItem(menu, "✨ AI 拆解此节点为子架构", #selector(contextAIExpand))
                }
            }
            menu.addItem(.separator())
            addMenuItem(menu, "复制 (⌘C)", #selector(contextCopy))
            addMenuItem(menu, "拷贝副本 (⌘D)", #selector(contextDuplicate))
            menu.addItem(.separator())
            addMenuItem(menu, "置于顶层", #selector(contextBringFront))
            addMenuItem(menu, "置于底层", #selector(contextSendBack))

            if store.selectedIDs.count >= 2 {
                addMenuItem(menu, "组合元素 (⌘G)", #selector(contextGroup))
            }
            if store.selectedElements.contains(where: { $0.groupID != nil }) {
                addMenuItem(menu, "取消组合 (⇧⌘G)", #selector(contextUngroup))
            }
            let lockTitle = store.selectedElements.contains(where: { !$0.isLocked }) ? "锁定位置 (⌘L)" : "解锁位置 (⌘L)"
            addMenuItem(menu, lockTitle, #selector(contextToggleLock))
            menu.addItem(.separator())
            addMenuItem(menu, "删除", #selector(contextDelete))
        } else {
            addMenuItem(menu, "粘贴到此处 (⌘V)", #selector(contextPasteHere))
            addMenuItem(menu, "在此添加便签", #selector(contextAddStickyHere))
            addMenuItem(menu, "在此创建思维导图 (M)", #selector(contextAddMindMapHere))
            addMenuItem(menu, "在此插入表格 (G)", #selector(contextAddTableHere))
            menu.addItem(.separator())
            addMenuItem(menu, "✨ AI & Skills 架构工作室…", #selector(contextOpenAI))
            addMenuItem(menu, "✨ AI 总结当前画布为便签", #selector(contextAIExplain))
            addMenuItem(menu, "一键整齐自动排版 (⇧⌘L)", #selector(contextAutoLayout))
            menu.addItem(.separator())
            addMenuItem(menu, "复制画布为 2× PNG (⇧⌘C)", #selector(contextCopyPNG))
            addMenuItem(menu, "适配全部内容 (⇧1)", #selector(contextZoomFit))
        }
        return menu
    }

    private func addMenuItem(_ menu: NSMenu, _ title: String, _ selector: Selector) {
        let item = NSMenuItem(title: title, action: selector, keyEquivalent: "")
        item.target = self
        menu.addItem(item)
    }

    @objc private func contextEditText() {
        if let id = store.selectedIDs.first { beginInlineEditing(for: id) }
    }
    @objc private func contextMindMapAddChild() {
        if let id = store.selectedIDs.first, let newID = store.addMindMapChild(to: id) {
            beginInlineEditing(for: newID)
        }
    }
    @objc private func contextMindMapAddSibling() {
        if let id = store.selectedIDs.first, let newID = store.addMindMapSibling(of: id) {
            beginInlineEditing(for: newID)
        }
    }
    @objc private func contextMindMapToggleCollapse() {
        if let id = store.selectedIDs.first { store.toggleMindMapCollapse(nodeID: id) }
    }
    @objc private func contextMindMapExportMD() {
        if let id = store.selectedIDs.first { store.exportMindMapMarkdown(containing: id) }
    }
    @objc private func contextTableAddRow() {
        if let id = store.selectedIDs.first { store.addTableRow(elementID: id) }
    }
    @objc private func contextTableAddCol() {
        if let id = store.selectedIDs.first { store.addTableColumn(elementID: id) }
    }
    @objc private func contextTableExportMD() {
        if let id = store.selectedIDs.first { store.exportTableMarkdown(elementID: id) }
    }
    @objc private func contextAddMindMapHere() {
        if let rootID = store.insertMindMap(at: lastRightClickWorld) {
            beginInlineEditing(for: rootID)
        }
    }
    @objc private func contextAddTableHere() {
        _ = store.insertTable(at: lastRightClickWorld)
    }
    @objc private func contextAIExpand() { store.aiExpandSelectedNode() }
    @objc private func contextCopy() { store.copySelectedElements() }
    @objc private func contextDuplicate() { store.duplicateSelectedElements() }
    @objc private func contextBringFront() { store.bringSelectedToFront() }
    @objc private func contextSendBack() { store.sendSelectedToBack() }
    @objc private func contextGroup() { store.groupSelectedElements() }
    @objc private func contextUngroup() { store.ungroupSelectedElements() }
    @objc private func contextToggleLock() { store.toggleLockSelectedElements() }
    @objc private func contextDelete() { store.deleteSelectedElements() }
    @objc private func contextPasteHere() { store.pasteFromClipboard(at: lastRightClickWorld) }
    @objc private func contextAddStickyHere() {
        let note = CanvasElement(
            kind: .stickyNote,
            frame: Rect2D(x: lastRightClickWorld.x - 92, y: lastRightClickWorld.y - 60, width: 192, height: 124),
            text: "",
            fontSize: 14,
            strokeColor: .amber,
            fillColor: .fillYellow,
            fillStyle: .solid,
            zIndex: store.nextZIndex()
        )
        store.addElement(note)
        beginInlineEditing(for: note.id)
    }
    @objc private func contextOpenAI() { store.isAISheetVisible = true }
    @objc private func contextAIExplain() { store.aiExplainBoardToStickyNote() }
    @objc private func contextAutoLayout() { store.autoLayoutCurrentPage() }
    @objc private func contextCopyPNG() { store.copyCanvasAsPNG() }
    @objc private func contextZoomFit() { store.zoomToFit() }

    // MARK: - Coordinate Conversion & Selection Bounds

    private func screenPoint(from event: NSEvent) -> CGPoint {
        convert(event.locationInWindow, from: nil)
    }

    private func worldPoint(from screen: CGPoint) -> Point2D {
        store.document.viewport.worldPoint(from: Point2D(screen))
    }

    private func snapIfNeeded(_ pt: Point2D) -> Point2D {
        guard store.document.snapToGrid else { return pt }
        let g = max(store.document.gridSize, 8)
        return Point2D(x: (pt.x / g).rounded() * g, y: (pt.y / g).rounded() * g)
    }

    private func selectionUnionRect() -> Rect2D? {
        let selected = store.selectedElements.filter { !$0.kind.isConnector && $0.kind != .freehand }
        guard let first = selected.first else { return nil }
        return selected.dropFirst().reduce(first.frame.standardized) { $0.union($1.frame.standardized) }
    }

    // MARK: - Native Dynamic Cursor Feedback

    private func updateCursor(at world: Point2D) {
        if isSpaceHeld || store.activeTool == .hand {
            if case .panning = mode { NSCursor.closedHand.set() } else { NSCursor.openHand.set() }
            return
        }
        if store.activeTool != .select {
            NSCursor.crosshair.set()
            return
        }

        let zoom = store.document.viewport.zoom

        // Check MindMap '+' or collapse pill
        for el in store.document.elements where el.kind == .mindMapNode {
            let pt = CanvasGeometryEngine.mindMapQuickAddPosition(for: el, in: store.document.elements)
            if world.distance(to: pt) <= 13.0 / max(zoom, 0.5) {
                NSCursor.pointingHand.set()
                return
            }
        }

        // Check hovered anchor port
        if hoveredPort != nil {
            NSCursor.crosshair.set()
            return
        }

        // Check selected table controls (column dividers + '+' bars)
        if store.selectedIDs.count == 1, let sid = store.selectedIDs.first,
           let tbl = store.document.element(withID: sid), tbl.kind == .table, !tbl.isLocked {
            if CanvasGeometryEngine.hitTestTableColumnDivider(point: world, tableElement: tbl, zoom: zoom) != nil {
                NSCursor.resizeLeftRight.set()
                return
            }
            if CanvasGeometryEngine.tableAddRowButtonRect(for: tbl, zoom: zoom).contains(world)
                || CanvasGeometryEngine.tableAddColButtonRect(for: tbl, zoom: zoom).contains(world) {
                NSCursor.pointingHand.set()
                return
            }
        }

        // Check rotation handle
        if store.selectedIDs.count == 1, let sid = store.selectedIDs.first,
           let only = store.document.element(withID: sid),
           only.kind.isClosedShape && only.kind != .frame && only.kind != .table && only.kind != .mindMapNode && !only.isLocked,
           CanvasGeometryEngine.hitTestRotationHandle(point: world, selectionRect: only.frame, zoom: zoom) {
            NSCursor.pointingHand.set()
            return
        }

        // Check resize handles
        if let union = selectionUnionRect(),
           let handle = CanvasGeometryEngine.hitTestResizeHandle(point: world, selectionRect: union, zoom: zoom) {
            switch handle {
            case .left, .right: NSCursor.resizeLeftRight.set()
            case .top, .bottom: NSCursor.resizeUpDown.set()
            default: NSCursor.crosshair.set()
            }
            return
        }

        NSCursor.arrow.set()
    }

    // MARK: - Trackpad Pan & Pinch Zoom

    override func scrollWheel(with event: NSEvent) {
        let loc = screenPoint(from: event)
        if event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option) {
            let factor = exp(event.scrollingDeltaY * 0.008)
            store.zoom(by: factor, around: Point2D(loc))
            updateInlineEditorFrame()
            needsDisplay = true
            return
        }

        let dx = event.hasPreciseScrollingDeltas ? event.scrollingDeltaX : event.scrollingDeltaX * 14
        let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : event.scrollingDeltaY * 14
        store.pan(dx: dx, dy: dy)
        updateInlineEditorFrame()
        needsDisplay = true
    }

    override func magnify(with event: NSEvent) {
        let loc = screenPoint(from: event)
        let factor = 1.0 + Double(event.magnification)
        store.zoom(by: factor, around: Point2D(loc))
        updateInlineEditorFrame()
        needsDisplay = true
    }

    // MARK: - Mouse Hover & Interaction

    override func mouseMoved(with event: NSEvent) {
        let world = worldPoint(from: screenPoint(from: event))
        let zoom = store.document.viewport.zoom
        let tol = 8.0 / max(zoom, 0.25)

        // Check anchor ports on currently hovered or selected element first
        var foundPort: (UUID, AnchorSide)?
        var portCandidates: [CanvasElement] = []
        if let hid = hoveredElementID, let el = store.document.element(withID: hid) { portCandidates.append(el) }
        if store.selectedIDs.count == 1, let sid = store.selectedIDs.first, let el = store.document.element(withID: sid) {
            if !portCandidates.contains(where: { $0.id == sid }) { portCandidates.append(el) }
        }
        for candidate in portCandidates {
            if let side = CanvasGeometryEngine.hitTestAnchorPort(point: world, element: candidate, zoom: zoom) {
                foundPort = (candidate.id, side)
                break
            }
        }

        let hit = CanvasGeometryEngine.hitTest(point: world, in: store.document, tolerance: tol)
        let newHovered = foundPort?.0 ?? hit?.id
        let portChanged = hoveredPort?.elementID != foundPort?.0 || hoveredPort?.side != foundPort?.1
        if newHovered != hoveredElementID || portChanged {
            hoveredElementID = newHovered
            hoveredPort = foundPort
            needsDisplay = true
        }
        updateCursor(at: world)
    }

    override func otherMouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        mode = .panning(lastScreen: screenPoint(from: event))
        NSCursor.closedHand.set()
    }

    override func otherMouseDragged(with event: NSEvent) {
        if case .panning(let last) = mode {
            let cur = screenPoint(from: event)
            store.pan(dx: cur.x - last.x, dy: cur.y - last.y)
            mode = .panning(lastScreen: cur)
            updateInlineEditorFrame()
            needsDisplay = true
        }
    }

    override func otherMouseUp(with event: NSEvent) {
        mode = .none
        NSCursor.arrow.set()
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        commitInlineEditing()

        let screen = screenPoint(from: event)
        let world = worldPoint(from: screen)
        let zoom = store.document.viewport.zoom

        if isSpaceHeld || store.activeTool == .hand {
            mode = .panning(lastScreen: screen)
            NSCursor.closedHand.set()
            return
        }

        if store.activeTool == .select {
            // 0. Check direct click on Mind Map '+' quick-add or '+N' expand badge!
            let hiddenMM = MindMapLayoutEngine.hiddenNodeIDs(in: store.document.elements)
            for el in store.document.elements where el.kind == .mindMapNode && !hiddenMM.contains(el.id) {
                let pt = CanvasGeometryEngine.mindMapQuickAddPosition(for: el, in: store.document.elements)
                if world.distance(to: pt) <= 13.0 / max(zoom, 0.5) {
                    if el.isMindMapCollapsed {
                        store.toggleMindMapCollapse(nodeID: el.id)
                    } else if let childID = store.addMindMapChild(to: el.id) {
                        beginInlineEditing(for: childID)
                    }
                    needsDisplay = true
                    return
                }
            }

            // 1. Check drag-out from any glowing anchor port -> instant bound arrow (Draw.io / Excalidraw magic!)
            if let port = hoveredPort, let sourceEl = store.document.element(withID: port.elementID) {
                let anchorPt = sourceEl.anchorPoint(for: port.side)
                let draft = CanvasElement(
                    kind: .arrow,
                    frame: Rect2D(origin: anchorPt, size: .zero),
                    points: [anchorPt, world],
                    strokeColor: store.defaultStrokeColor,
                    strokeWidth: store.defaultStrokeWidth,
                    strokeStyle: store.defaultStrokeStyle,
                    roughness: store.document.renderStyle == .architectural ? 0 : store.defaultRoughness,
                    zIndex: store.nextZIndex(),
                    startBinding: ElementBinding(elementID: sourceEl.id, anchor: port.side),
                    routing: store.defaultRouting,
                    endArrowHead: .openArrow
                )
                mode = .creating(draft: draft, startWorld: anchorPt)
                needsDisplay = true
                return
            }

            // 2. Check selected table '+' add row/col edge bars & column divider drag!
            if store.selectedIDs.count == 1, let sid = store.selectedIDs.first,
               let tbl = store.document.element(withID: sid), tbl.kind == .table, !tbl.isLocked {
                if CanvasGeometryEngine.tableAddRowButtonRect(for: tbl, zoom: zoom).contains(world) {
                    store.addTableRow(elementID: sid)
                    needsDisplay = true
                    return
                }
                if CanvasGeometryEngine.tableAddColButtonRect(for: tbl, zoom: zoom).contains(world) {
                    store.addTableColumn(elementID: sid)
                    needsDisplay = true
                    return
                }
                if let dividerIdx = CanvasGeometryEngine.hitTestTableColumnDivider(point: world, tableElement: tbl, zoom: zoom) {
                    store.pushUndoSnapshot()
                    let weights = tbl.tableData?.normalizedColumnFractions ?? []
                    mode = .resizingTableColumn(elementID: sid, dividerIndex: dividerIdx, initialWeights: weights, startWorldX: world.x)
                    NSCursor.resizeLeftRight.set()
                    return
                }
            }

            // 3. Double-click: borderless inline text editing (including exact Table cell!)
            if event.clickCount == 2 {
                let tol = 8.0 / max(zoom, 0.25)
                if let hit = CanvasGeometryEngine.hitTest(point: world, in: store.document, tolerance: tol), hit.kind != .image {
                    store.selectedIDs = [hit.id]
                    if hit.kind == .table, let cell = CanvasGeometryEngine.tableCellAt(point: world, in: hit) {
                        selectedTableCell = (hit.id, cell.row, cell.col)
                        beginInlineEditing(for: hit.id, tableCell: cell)
                    } else {
                        beginInlineEditing(for: hit.id)
                    }
                    return
                } else {
                    let textEl = CanvasElement(
                        kind: .text,
                        frame: Rect2D(x: world.x - 4, y: world.y - 12, width: 220, height: 34),
                        text: "",
                        fontSize: 18,
                        strokeColor: store.defaultStrokeColor,
                        fillColor: .clear,
                        zIndex: store.nextZIndex()
                    )
                    store.addElement(textEl)
                    beginInlineEditing(for: textEl.id)
                    return
                }
            }

            // 4. Connector start/end endpoint handle dragging
            if store.selectedIDs.count == 1,
               let onlyID = store.selectedIDs.first,
               let onlyEl = store.document.element(withID: onlyID),
               onlyEl.kind.isConnector,
               !onlyEl.isLocked,
               let endHandle = CanvasGeometryEngine.hitTestConnectorEndpoint(
                   point: world,
                   connector: onlyEl,
                   in: store.document,
                   zoom: zoom
               ) {
                store.pushUndoSnapshot()
                mode = .draggingConnectorEnd(elementID: onlyID, end: endHandle)
                return
            }

            // 5. Rotation handle for single rotatable shape
            if store.selectedIDs.count == 1,
               let onlyID = store.selectedIDs.first,
               let onlyEl = store.document.element(withID: onlyID),
               onlyEl.kind.isClosedShape && onlyEl.kind != .frame && onlyEl.kind != .table && onlyEl.kind != .mindMapNode && !onlyEl.isLocked,
               CanvasGeometryEngine.hitTestRotationHandle(point: world, selectionRect: onlyEl.frame, zoom: zoom) {
                store.pushUndoSnapshot()
                let c = onlyEl.frame.center
                let startAngle = atan2(world.y - c.y, world.x - c.x)
                mode = .rotating(elementID: onlyID, center: c, startAngle: startAngle, initialRotation: onlyEl.rotation)
                return
            }

            // 6. Resize handles (supports BOTH single shape AND multi-element proportional group resize!)
            if let union = selectionUnionRect(),
               let handle = CanvasGeometryEngine.hitTestResizeHandle(point: world, selectionRect: union, zoom: zoom) {
                let unlocked = store.selectedElements.filter { !$0.isLocked && !$0.kind.isConnector && $0.kind != .freehand }
                if unlocked.count == 1, let only = unlocked.first {
                    store.pushUndoSnapshot()
                    mode = .resizingSingle(elementID: only.id, handle: handle, initialFrame: only.frame, initialFontSize: only.fontSize, startWorld: world)
                    return
                } else if unlocked.count >= 2 {
                    store.pushUndoSnapshot()
                    let map = Dictionary(uniqueKeysWithValues: unlocked.map { ($0.id, $0.frame.standardized) })
                    mode = .resizingGroup(handle: handle, initialUnion: union, initialFrames: map, startWorld: world)
                    return
                }
            }

            // 7. Element hit test (expands groups automatically + tracks active table cell)
            let tol = 8.0 / max(zoom, 0.25)
            if let hit = CanvasGeometryEngine.hitTest(point: world, in: store.document, tolerance: tol) {
                if hit.kind == .table, let cell = CanvasGeometryEngine.tableCellAt(point: world, in: hit) {
                    selectedTableCell = (hit.id, cell.row, cell.col)
                } else {
                    selectedTableCell = nil
                }

                if event.modifierFlags.contains(.shift) {
                    store.selectElementExpandingGroup(hit.id, additive: true)
                } else if !store.selectedIDs.contains(hit.id) {
                    store.selectElementExpandingGroup(hit.id, additive: false)
                }

                mode = .moving(lastWorld: world, didPushUndo: false, clonedOnOption: false)
                needsDisplay = true
                return
            }

            // 8. Empty space -> marquee select
            selectedTableCell = nil
            if !event.modifierFlags.contains(.shift) {
                store.selectedIDs.removeAll()
            }
            mode = .marquee(startWorld: world, currentWorld: world)
            needsDisplay = true
            return
        }

        // Drawing tools
        guard let kind = store.activeTool.elementKind else { return }
        let start = snapIfNeeded(world)

        if kind == .mindMapNode {
            if let rootID = store.insertMindMap(at: start) {
                store.activeTool = .select
                beginInlineEditing(for: rootID)
            }
            return
        }

        if kind == .table {
            _ = store.insertTable(at: start)
            store.activeTool = .select
            return
        }

        if kind == .text {
            // Support BOTH click (auto 220x42 text box) AND click-and-drag (custom width text box)!
            let textDraft = CanvasElement(
                kind: .text,
                frame: Rect2D(x: start.x, y: start.y, width: 2, height: 2),
                text: "",
                fontSize: max(store.defaultFontSize, 18),
                isBold: store.defaultIsBold,
                fontFamily: store.defaultFontFamily,
                textAlignment: .left,
                strokeColor: store.defaultStrokeColor,
                fillColor: .clear,
                zIndex: store.nextZIndex()
            )
            mode = .creating(draft: textDraft, startWorld: start)
            needsDisplay = true
            return
        }

        let draft: CanvasElement
        if kind.isConnector {
            let binding = CanvasGeometryEngine.nearestBindableElement(to: start, in: store.document)
            let snappedStart = binding.flatMap { b in
                store.document.element(withID: b.elementID)?.anchorPoint(for: b.anchor, toward: start)
            } ?? start

            draft = CanvasElement(
                kind: kind,
                frame: Rect2D(origin: snappedStart, size: .zero),
                points: [snappedStart, snappedStart],
                strokeColor: store.defaultStrokeColor,
                strokeWidth: store.defaultStrokeWidth,
                strokeStyle: store.defaultStrokeStyle,
                roughness: store.document.renderStyle == .architectural ? 0 : store.defaultRoughness,
                zIndex: store.nextZIndex(),
                startBinding: binding,
                routing: store.defaultRouting,
                endArrowHead: kind == .arrow ? .openArrow : .none
            )
        } else if kind == .freehand {
            draft = CanvasElement(
                kind: .freehand,
                frame: Rect2D(origin: start, size: .zero),
                points: [start],
                strokeColor: store.defaultStrokeColor,
                strokeWidth: max(store.defaultStrokeWidth, 2.5),
                strokeStyle: store.defaultStrokeStyle,
                roughness: 0,
                zIndex: store.nextZIndex()
            )
        } else {
            let fill: CanvasColor
            let fillStyle: NodaCore.FillStyle
            if kind == .stickyNote {
                fill = .fillYellow
                fillStyle = .solid
            } else if kind == .frame {
                fill = .fillSlate
                fillStyle = .solid
            } else {
                fill = store.defaultFillColor
                fillStyle = store.document.renderStyle == .architectural ? .solid : store.defaultFillStyle
            }

            draft = CanvasElement(
                kind: kind,
                frame: Rect2D(origin: start, size: Size2D(width: 2, height: 2)),
                strokeColor: kind == .stickyNote ? .amber : (kind == .frame ? .slate : store.defaultStrokeColor),
                fillColor: fill,
                fillStyle: fillStyle,
                strokeWidth: store.defaultStrokeWidth,
                strokeStyle: kind == .frame ? .dashed : store.defaultStrokeStyle,
                roughness: store.document.renderStyle == .architectural ? 0 : store.defaultRoughness,
                opacity: kind == .frame ? 0.55 : 1.0,
                zIndex: store.nextZIndex()
            )
        }

        mode = .creating(draft: draft, startWorld: start)
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        let screen = screenPoint(from: event)
        let world = worldPoint(from: screen)

        switch mode {
        case .none:
            break

        case .panning(let last):
            store.pan(dx: screen.x - last.x, dy: screen.y - last.y)
            mode = .panning(lastScreen: screen)
            updateInlineEditorFrame()
            needsDisplay = true

        case .moving(let lastWorld, let didPushUndo, let clonedOnOption):
            let movable = store.selectedElements.filter { !$0.isLocked }
            guard !movable.isEmpty else { return }

            var alreadyCloned = clonedOnOption
            // Option+Drag clones selected elements cleanly in place (Figma / macOS standard!)
            if !didPushUndo && event.modifierFlags.contains(.option) && !alreadyCloned {
                store.duplicateSelectedElementsInPlace()
                alreadyCloned = true
            } else if !didPushUndo {
                store.pushUndoSnapshot()
            }

            var dx = world.x - lastWorld.x
            var dy = world.y - lastWorld.y

            let movingBoxes = store.selectedElements.filter { !$0.isLocked && !$0.kind.isConnector }.map(\.boundingBox)
            if let first = movingBoxes.first {
                let movingUnion = movingBoxes.dropFirst().reduce(first) { $0.union($1) }
                let proposed = Rect2D(
                    x: movingUnion.x + dx,
                    y: movingUnion.y + dy,
                    width: movingUnion.width,
                    height: movingUnion.height
                )
                let statics = store.document.elements.filter { !store.selectedIDs.contains($0.id) }
                let snap = CanvasGeometryEngine.computeSnap(
                    movingBounds: proposed,
                    staticElements: statics,
                    threshold: 6.0 / max(store.document.viewport.zoom, 0.25)
                )
                dx += snap.dx
                dy += snap.dy
                alignmentGuides = snap.guides
            }

            var movingIDs = store.selectedIDs
            if !event.modifierFlags.contains(.option) || alreadyCloned {
                for id in store.selectedIDs {
                    if store.document.element(withID: id)?.kind == .mindMapNode {
                        movingIDs.formUnion(MindMapLayoutEngine.descendantIDs(of: id, in: store.document.elements))
                    }
                }
            }

            for idx in store.document.elements.indices where movingIDs.contains(store.document.elements[idx].id) {
                if !store.document.elements[idx].isLocked {
                    store.document.elements[idx].translate(dx: dx, dy: dy)
                }
            }
            mode = .moving(lastWorld: Point2D(x: lastWorld.x + dx, y: lastWorld.y + dy), didPushUndo: true, clonedOnOption: alreadyCloned)
            store.bumpRevision()
            needsDisplay = true

        case .resizingSingle(let elementID, let handle, let initialFrame, let initialFontSize, let startWorld):
            let delta = Point2D(x: world.x - startWorld.x, y: world.y - startWorld.y)
            var updated = CanvasGeometryEngine.resizedRect(initial: initialFrame, handle: handle, delta: delta)
            let isCorner: Bool = (handle == .topLeft || handle == .topRight || handle == .bottomLeft || handle == .bottomRight)
            if let existing = store.document.element(withID: elementID), existing.kind == .text, isCorner {
                let scale = max(0.4, updated.height / max(initialFrame.height, 18))
                let newFont = max(10, min(72, (initialFontSize * scale).rounded()))
                liveDimensionBadge = "\(Int(newFont)) pt"
                store.updateElement(id: elementID, recordUndo: false) { el in
                    el.frame = updated
                    el.fontSize = newFont
                }
            } else {
                if event.modifierFlags.contains(.shift), initialFrame.width > 1, initialFrame.height > 1 {
                    let aspect = initialFrame.width / initialFrame.height
                    updated.height = updated.width / aspect
                }
                liveDimensionBadge = "\(Int(updated.width.rounded())) × \(Int(updated.height.rounded()))"
                store.updateElement(id: elementID, recordUndo: false) { el in
                    el.frame = updated
                }
            }
            needsDisplay = true

        case .resizingGroup(let handle, let initialUnion, let initialFrames, let startWorld):
            let delta = Point2D(x: world.x - startWorld.x, y: world.y - startWorld.y)
            let newUnion = CanvasGeometryEngine.resizedRect(initial: initialUnion, handle: handle, delta: delta, minSize: 40)
            let sx = newUnion.width / max(initialUnion.width, 1)
            let sy = newUnion.height / max(initialUnion.height, 1)
            liveDimensionBadge = "\(Int(newUnion.width.rounded())) × \(Int(newUnion.height.rounded()))"
            for (id, orig) in initialFrames {
                let scaled = Rect2D(
                    x: newUnion.x + (orig.x - initialUnion.x) * sx,
                    y: newUnion.y + (orig.y - initialUnion.y) * sy,
                    width: max(orig.width * sx, 20),
                    height: max(orig.height * sy, 20)
                )
                store.updateElement(id: id, recordUndo: false) { $0.frame = scaled }
            }
            needsDisplay = true

        case .rotating(let elementID, let center, let startAngle, let initialRotation):
            let currentAngle = atan2(world.y - center.y, world.x - center.x)
            var rot = initialRotation + (currentAngle - startAngle)
            if event.modifierFlags.contains(.shift) {
                let step = Double.pi / 12.0 // 15° snap
                rot = (rot / step).rounded() * step
            }
            let deg = Int(((rot * 180.0 / .pi).truncatingRemainder(dividingBy: 360.0)).rounded())
            liveDimensionBadge = "\(deg)°"
            store.updateElement(id: elementID, recordUndo: false) { $0.rotation = rot }
            needsDisplay = true

        case .resizingTableColumn(let elementID, let dividerIndex, let initialWeights, let startWorldX):
            guard let tbl = store.document.element(withID: elementID),
                  dividerIndex > 0 && dividerIndex < initialWeights.count else { return }
            let deltaFrac = (world.x - startWorldX) / max(tbl.frame.width, 40)
            var updated = initialWeights
            let minFrac = 0.08
            let combined = initialWeights[dividerIndex - 1] + initialWeights[dividerIndex]
            let newLeft = max(minFrac, min(combined - minFrac, initialWeights[dividerIndex - 1] + deltaFrac))
            updated[dividerIndex - 1] = newLeft
            updated[dividerIndex] = combined - newLeft
            store.updateElement(id: elementID, recordUndo: false) { el in
                el.tableData?.columnWeights = updated
            }
            needsDisplay = true

        case .draggingConnectorEnd(let elementID, let end):
            let pt = snapIfNeeded(world)
            store.updateElement(id: elementID, recordUndo: false) { conn in
                if conn.points.count < 2 { conn.points = [pt, pt] }
                let excludeID = (end == .start) ? conn.endBinding?.elementID : conn.startBinding?.elementID
                let binding = CanvasGeometryEngine.nearestBindableElement(to: pt, in: store.document, excluding: excludeID)
                snapTargetBinding = binding
                let resolved = binding.flatMap { b in
                    store.document.element(withID: b.elementID)?.anchorPoint(for: b.anchor, toward: pt)
                } ?? pt

                if end == .start {
                    conn.startBinding = binding
                    conn.points[0] = resolved
                } else {
                    conn.endBinding = binding
                    conn.points[conn.points.count - 1] = resolved
                }
            }
            needsDisplay = true

        case .marquee(let startWorld, _):
            let rect = Rect2D(from: startWorld, to: world)
            mode = .marquee(startWorld: startWorld, currentWorld: world)
            let hiddenMM = MindMapLayoutEngine.hiddenNodeIDs(in: store.document.elements)
            store.selectedIDs = Set(
                store.document.elements
                    .filter { !hiddenMM.contains($0.id) && $0.boundingBox.intersects(rect) }
                    .map(\.id)
            )
            needsDisplay = true

        case .creating(var draft, let startWorld):
            let current = snapIfNeeded(world)
            if draft.kind == .freehand {
                if let last = draft.points.last, last.distance(to: world) >= 2.5 {
                    draft.points.append(world)
                }
            } else if draft.kind.isConnector {
                let binding = CanvasGeometryEngine.nearestBindableElement(
                    to: current,
                    in: store.document,
                    excluding: draft.startBinding?.elementID
                )
                snapTargetBinding = binding
                draft.endBinding = binding
                let targetPt = binding.flatMap { b in
                    store.document.element(withID: b.elementID)?.anchorPoint(for: b.anchor, toward: draft.points.first)
                } ?? current
                if draft.points.count >= 2 {
                    draft.points[draft.points.count - 1] = targetPt
                } else {
                    draft.points = [startWorld, targetPt]
                }
            } else {
                var box = Rect2D(from: startWorld, to: current)
                if event.modifierFlags.contains(.shift) {
                    let side = max(box.width, box.height)
                    box.width = side
                    box.height = side
                }
                draft.frame = box
                liveDimensionBadge = "\(Int(box.width.rounded())) × \(Int(box.height.rounded()))"
            }
            mode = .creating(draft: draft, startWorld: startWorld)
            needsDisplay = true
        }
    }

    override func mouseUp(with event: NSEvent) {
        alignmentGuides = []
        snapTargetBinding = nil
        liveDimensionBadge = nil

        switch mode {
        case .creating(var draft, _):
            let shouldCommit: Bool
            if draft.kind == .freehand {
                shouldCommit = draft.points.count >= 2
            } else if draft.kind.isConnector {
                shouldCommit = (draft.points.first?.distance(to: draft.points.last ?? .zero) ?? 0) >= 8
            } else if draft.kind == .text {
                if draft.frame.width < 24 && draft.frame.height < 24 {
                    draft.frame = Rect2D(x: draft.frame.x - 4, y: draft.frame.y - 16, width: 220, height: 42)
                } else {
                    draft.frame.width = max(draft.frame.width, 120)
                    draft.frame.height = max(draft.frame.height, 38)
                }
                store.addElement(draft, recordUndo: true, select: true)
                store.activeTool = .select
                mode = .none
                beginInlineEditing(for: draft.id)
                needsDisplay = true
                return
            } else {
                if draft.frame.width < 12 && draft.frame.height < 12 {
                    let defaultW: Double = draft.kind == .stickyNote ? 184 : (draft.kind == .frame ? 340 : 164)
                    let defaultH: Double = draft.kind == .stickyNote ? 130 : (draft.kind == .frame ? 220 : 76)
                    draft.frame = Rect2D(
                        x: draft.frame.x - defaultW / 2,
                        y: draft.frame.y - defaultH / 2,
                        width: defaultW,
                        height: defaultH
                    )
                }
                shouldCommit = true
            }

            if shouldCommit {
                store.addElement(draft, recordUndo: true, select: true)
                store.saveCurrentBoard(silent: true)
                if draft.kind != .freehand {
                    store.activeTool = .select
                }
            }
        case .moving(_, let didPushUndo, _) where didPushUndo:
            store.saveCurrentBoard(silent: true)
        case .resizingSingle, .resizingGroup, .rotating, .resizingTableColumn, .draggingConnectorEnd:
            store.saveCurrentBoard(silent: true)
        default:
            break
        }

        mode = .none
        updateCursor(at: worldPoint(from: screenPoint(from: event)))
        needsDisplay = true
    }

    // MARK: - Keyboard Shortcuts

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 {
            isSpaceHeld = true
            NSCursor.openHand.set()
            return
        }

        if event.keyCode == 53 {
            store.selectedIDs.removeAll()
            selectedTableCell = nil
            store.activeTool = .select
            store.isSearchVisible = false
            needsDisplay = true
            return
        }

        if event.keyCode == 51 || event.keyCode == 117 {
            store.deleteSelectedElements()
            needsDisplay = true
            return
        }

        // Tab on MindMap node -> add child & edit!
        if event.keyCode == 48,
           store.selectedIDs.count == 1,
           let id = store.selectedIDs.first,
           store.document.element(withID: id)?.kind == .mindMapNode {
            if let childID = store.addMindMapChild(to: id) {
                beginInlineEditing(for: childID)
            }
            return
        }

        // Return -> Cmd+Return adds sibling on MindMap; plain Return edits active shape or table cell
        if event.keyCode == 36, store.selectedIDs.count == 1, let id = store.selectedIDs.first,
           let el = store.document.element(withID: id), el.kind != .image {
            if el.kind == .mindMapNode && (event.modifierFlags.contains(.command) || event.modifierFlags.contains(.option)) {
                if let siblingID = store.addMindMapSibling(of: id) {
                    beginInlineEditing(for: siblingID)
                }
                return
            }
            if el.kind == .table {
                let cell = (selectedTableCell?.elementID == id) ? (selectedTableCell!.row, selectedTableCell!.col) : (0, 0)
                beginInlineEditing(for: id, tableCell: cell)
            } else {
                beginInlineEditing(for: id)
            }
            return
        }

        let step = event.modifierFlags.contains(.shift) ? 10.0 : 2.0
        switch event.keyCode {
        case 123: nudgeSelection(dx: -step, dy: 0); return
        case 124: nudgeSelection(dx: step, dy: 0); return
        case 125: nudgeSelection(dx: 0, dy: step); return
        case 126: nudgeSelection(dx: 0, dy: -step); return
        default: break
        }

        // Support Figma-style Shift+1 zoom-to-fit on canvas (without hijacking '!' in text fields!)
        if event.modifierFlags.contains(.shift),
           !event.modifierFlags.contains(.command),
           !event.modifierFlags.contains(.control),
           event.keyCode == 18 {
            store.zoomToFit()
            needsDisplay = true
            return
        }

        if !event.modifierFlags.contains(.command),
           !event.modifierFlags.contains(.control),
           let chars = event.charactersIgnoringModifiers?.uppercased() {
            if let matched = CanvasTool.allCases.first(where: { $0.shortcutKey == chars }) {
                store.activeTool = matched
                needsDisplay = true
                return
            }
        }

        super.keyDown(with: event)
    }

    override func keyUp(with event: NSEvent) {
        if event.keyCode == 49 {
            isSpaceHeld = false
            NSCursor.arrow.set()
            return
        }
        super.keyUp(with: event)
    }

    private func nudgeSelection(dx: Double, dy: Double) {
        guard !store.selectedIDs.isEmpty else { return }
        store.updateSelectedElements(recordUndo: true) { el in
            if !el.isLocked {
                el.translate(dx: dx, dy: dy)
            }
        }
        store.saveCurrentBoard(silent: true)
        needsDisplay = true
    }

    // MARK: - Borderless Seamless Inline Text Editor

    func triggerInlineEdit(for elementID: UUID) {
        if editingElementID == elementID {
            window?.makeFirstResponder(inlineTextView)
            return
        }
        beginInlineEditing(for: elementID)
    }

    func syncInlineEditorTypography() {
        guard let id = editingElementID,
              let textView = inlineTextView,
              let element = store.document.element(withID: id) else { return }

        let darkSystem = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let darkCanvas = store.document.resolvedBackgroundColor(systemDarkMode: darkSystem).isDarkColor

        let scaledFontSize = max(11, element.fontSize * store.document.viewport.zoom)
        let weight: NSFont.Weight = element.isBold ? .bold : .medium
        let effectiveFamily: TextFontFamily = element.fontFamily == .auto
            ? (store.document.renderStyle == .sketchy ? .handDrawn : .sans)
            : element.fontFamily

        let font: NSFont
        switch effectiveFamily {
        case .handDrawn:
            let base = NSFont.systemFont(ofSize: scaledFontSize, weight: weight)
            if let desc = base.fontDescriptor.withDesign(.rounded), let rounded = NSFont(descriptor: desc, size: scaledFontSize) {
                font = rounded
            } else {
                font = base
            }
        case .mono:
            font = NSFont.monospacedSystemFont(ofSize: scaledFontSize, weight: weight)
        case .sans, .auto:
            font = NSFont.systemFont(ofSize: scaledFontSize, weight: weight)
        }
        textView.font = font

        if editingTableCell == nil {
            switch element.textAlignment {
            case .left: textView.alignment = .left
            case .center: textView.alignment = .center
            case .right: textView.alignment = .right
            }
        }

        let filledLightCard = !element.fillColor.isClear && !element.fillColor.isDarkColor
            && (element.fillStyle == .solid || store.document.renderStyle == .architectural || element.kind == .stickyNote)
        let baseTextColor = element.textColor ?? element.strokeColor
        let textCG: CGColor
        if editingTableCell != nil {
            textCG = NSColor.labelColor.cgColor
        } else if darkCanvas && filledLightCard && baseTextColor.hex == CanvasColor.ink.hex {
            textCG = CanvasColor.ink.cgColor(darkCanvas: false)
        } else if darkCanvas && !filledLightCard {
            textCG = baseTextColor.readableCGColor(darkCanvas: true)
        } else {
            textCG = baseTextColor.cgColor(darkCanvas: darkCanvas)
        }
        textView.textColor = NSColor(cgColor: textCG) ?? .labelColor

        let screenRect = editorScreenRect(for: element, tableCell: editingTableCell)
        if editingTableCell != nil || element.kind.isConnector {
            textView.textContainerInset = NSSize(width: 6, height: max(4, (screenRect.height - scaledFontSize * 1.4) / 2))
        } else {
            let lineCount = max(1, textView.string.split(separator: "\n", omittingEmptySubsequences: false).count)
            let approxTextHeight = CGFloat(lineCount) * (scaledFontSize * 1.35)
            let basePad: CGFloat = element.kind == .database ? max(12, 18 * store.document.viewport.zoom) : 8
            switch element.textVerticalAlignment {
            case .top:
                textView.textContainerInset = NSSize(width: 6, height: basePad)
            case .middle:
                textView.textContainerInset = NSSize(width: 6, height: max(basePad, (screenRect.height - approxTextHeight) / 2))
            case .bottom:
                textView.textContainerInset = NSSize(width: 6, height: max(basePad, screenRect.height - approxTextHeight - basePad))
            }
        }
        updateInlineEditorFrame()
    }

    private func beginInlineEditing(for elementID: UUID, tableCell: (row: Int, col: Int)? = nil) {
        guard let element = store.document.element(withID: elementID) else { return }
        commitInlineEditing()

        editingElementID = elementID
        editingTableCell = tableCell
        store.editingElementID = elementID

        let screenRect = editorScreenRect(for: element, tableCell: tableCell)

        let scroll = NSScrollView(frame: screenRect)
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        scroll.borderType = .noBorder
        scroll.drawsBackground = (tableCell != nil || element.kind.isConnector || element.kind == .text)
        if element.kind == .text {
            scroll.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.05)
        } else if tableCell != nil || element.kind.isConnector {
            scroll.backgroundColor = NSColor.controlBackgroundColor.withAlphaComponent(0.95)
        } else {
            scroll.backgroundColor = .clear
        }
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = tableCell != nil ? 4 : 8
        if tableCell != nil || element.kind == .text || element.kind.isConnector {
            scroll.layer?.borderColor = NSColor.controlAccentColor.withAlphaComponent(0.75).cgColor
            scroll.layer?.borderWidth = 1.4
        }

        let textView = NSTextView(frame: scroll.bounds)
        textView.delegate = self
        if let cell = tableCell {
            textView.string = element.tableData?.cell(row: cell.row, col: cell.col) ?? ""
            textView.alignment = cell.row == 0 ? .center : .left
        } else {
            textView.string = element.text
        }
        textView.insertionPointColor = NSColor.controlAccentColor
        textView.isRichText = false
        textView.drawsBackground = false
        let scaledFontSize = max(11, element.fontSize * store.document.viewport.zoom)
        textView.textContainerInset = NSSize(width: 6, height: max(4, (screenRect.height - scaledFontSize * 1.4) / 2))
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.textContainer?.widthTracksTextView = true

        scroll.documentView = textView
        addSubview(scroll)
        inlineEditorScrollView = scroll
        inlineTextView = textView

        syncInlineEditorTypography()
        window?.makeFirstResponder(textView)
        textView.selectAll(nil)
        needsDisplay = true
    }

    private func editorScreenRect(for element: CanvasElement, tableCell: (row: Int, col: Int)? = nil) -> NSRect {
        let box: Rect2D
        if let cell = tableCell, element.kind == .table {
            box = CanvasGeometryEngine.tableCellRect(for: element, row: cell.row, col: cell.col)
        } else if element.kind.isConnector {
            let pts = CanvasGeometryEngine.resolvedConnectorPoints(for: element, in: store.document)
            let mid = (pts.first != nil && pts.last != nil)
                ? Point2D(x: (pts.first!.x + pts.last!.x) / 2, y: (pts.first!.y + pts.last!.y) / 2)
                : element.boundingBox.center
            box = Rect2D(x: mid.x - 95, y: mid.y - 20, width: 190, height: 40)
        } else {
            box = element.boundingBox
        }
        let tl = store.document.viewport.screenPoint(from: box.origin)
        let br = store.document.viewport.screenPoint(from: Point2D(x: box.maxX, y: box.maxY))
        return NSRect(
            x: tl.x,
            y: tl.y,
            width: max(br.x - tl.x, tableCell != nil ? 76 : 120),
            height: max(br.y - tl.y, tableCell != nil ? 30 : 38)
        )
    }

    private func updateInlineEditorFrame() {
        guard let id = editingElementID,
              let el = store.document.element(withID: id),
              let scroll = inlineEditorScrollView else { return }
        scroll.frame = editorScreenRect(for: el, tableCell: editingTableCell)
    }

    func textDidEndEditing(_ notification: Notification) {
        commitInlineEditing()
    }

    func textView(_ textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        // Never intercept Enter / Esc / Tab while Chinese/CJK IME composition is active!
        if textView.hasMarkedText() {
            return false
        }

        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            commitInlineEditing()
            return true
        }

        if let id = editingElementID, let cell = editingTableCell, let tableEl = store.document.element(withID: id), tableEl.kind == .table {
            let table = tableEl.tableData ?? TableData()
            let rows = max(table.rowCount, 1)
            let cols = max(table.colCount, 1)

            if commandSelector == #selector(NSResponder.insertTab(_:)) {
                commitInlineEditing()
                var nextCol = cell.col + 1
                var nextRow = cell.row
                if nextCol >= cols {
                    nextCol = 0
                    nextRow += 1
                    if nextRow >= rows { store.addTableRow(elementID: id) }
                }
                selectedTableCell = (id, nextRow, nextCol)
                beginInlineEditing(for: id, tableCell: (nextRow, nextCol))
                return true
            }
            if commandSelector == #selector(NSResponder.insertBacktab(_:)) {
                commitInlineEditing()
                var prevCol = cell.col - 1
                var prevRow = cell.row
                if prevCol < 0 {
                    prevCol = cols - 1
                    prevRow = max(0, prevRow - 1)
                }
                selectedTableCell = (id, prevRow, prevCol)
                beginInlineEditing(for: id, tableCell: (prevRow, prevCol))
                return true
            }
            if commandSelector == #selector(NSResponder.insertNewline(_:)) {
                commitInlineEditing()
                let nextRow = cell.row + 1
                if nextRow < rows {
                    selectedTableCell = (id, nextRow, cell.col)
                    beginInlineEditing(for: id, tableCell: (nextRow, cell.col))
                }
                return true
            }
        }

        if commandSelector == #selector(NSResponder.insertTab(_:)),
           let id = editingElementID,
           store.document.element(withID: id)?.kind == .mindMapNode {
            commitInlineEditing()
            if let childID = store.addMindMapChild(to: id) {
                beginInlineEditing(for: childID)
            }
            return true
        }

        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            if NSApp.currentEvent?.modifierFlags.contains(.command) == true {
                let currentID = editingElementID
                let isMindMap = currentID.flatMap { store.document.element(withID: $0)?.kind == .mindMapNode } ?? false
                commitInlineEditing()
                if isMindMap, let cid = currentID, let siblingID = store.addMindMapSibling(of: cid) {
                    beginInlineEditing(for: siblingID)
                }
                return true
            }
        }
        return false
    }

    private func commitInlineEditing() {
        guard let id = editingElementID, let textView = inlineTextView else { return }
        let updatedText = textView.string.trimmingCharacters(in: .whitespacesAndNewlines)
        let activeCell = editingTableCell

        inlineEditorScrollView?.removeFromSuperview()
        inlineEditorScrollView = nil
        inlineTextView = nil
        editingElementID = nil
        editingTableCell = nil
        store.editingElementID = nil

        if let cell = activeCell {
            store.updateTableCell(elementID: id, row: cell.row, col: cell.col, value: updatedText)
        } else if let el = store.document.element(withID: id) {
            if el.kind == .text && updatedText.isEmpty {
                store.selectedIDs = [id]
                store.deleteSelectedElements()
            } else if el.text != updatedText {
                store.updateElement(id: id, recordUndo: true) { item in
                    item.text = updatedText
                }
                if el.kind == .mindMapNode {
                    store.relayoutMindMap(containing: id)
                }
                store.saveCurrentBoard(silent: true)
            }
        }

        window?.makeFirstResponder(self)
        needsDisplay = true
    }
}
