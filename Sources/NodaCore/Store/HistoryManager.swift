import Foundation

/// Lightweight, asset-free snapshot of mutable board state for fast low-memory Undo/Redo.
/// Heavy binary `BoardDocument.assets` stay deduplicated outside the undo stack!
public struct HistorySnapshot: Sendable {
    public var actionName: String
    public var title: String
    public var renderStyle: RenderStyle
    public var background: CanvasBackground
    public var themePreset: CanvasThemePreset
    public var customBackgroundColor: CanvasColor
    public var pages: [BoardPage]
    public var activePageID: UUID
    public var metadata: [String: JSONValue]

    public init(from document: BoardDocument, actionName: String = "编辑") {
        self.actionName = actionName
        self.title = document.title
        self.renderStyle = document.renderStyle
        self.background = document.background
        self.themePreset = document.themePreset
        self.customBackgroundColor = document.customBackgroundColor
        self.pages = document.pages
        self.activePageID = document.activePageID
        self.metadata = document.metadata
    }

    public func apply(to document: inout BoardDocument) {
        document.title = title
        document.renderStyle = renderStyle
        document.background = background
        document.themePreset = themePreset
        document.customBackgroundColor = customBackgroundColor
        document.pages = pages
        document.activePageID = activePageID
        document.metadata = metadata
    }
}

public struct HistoryManager: Sendable {
    private var undoStack: [HistorySnapshot] = []
    private var redoStack: [HistorySnapshot] = []
    public let maxDepth: Int

    public init(maxDepth: Int = 100) {
        self.maxDepth = maxDepth
    }

    public var canUndo: Bool { !undoStack.isEmpty }
    public var canRedo: Bool { !redoStack.isEmpty }
    public var undoActionName: String? { undoStack.last?.actionName }
    public var redoActionName: String? { redoStack.last?.actionName }

    public mutating func record(_ document: BoardDocument, actionName: String = "编辑") {
        undoStack.append(HistorySnapshot(from: document, actionName: actionName))
        if undoStack.count > maxDepth {
            undoStack.removeFirst(undoStack.count - maxDepth)
        }
        redoStack.removeAll()
    }

    public mutating func undo(current: inout BoardDocument) -> String? {
        guard let previous = undoStack.popLast() else { return nil }
        redoStack.append(HistorySnapshot(from: current, actionName: previous.actionName))
        previous.apply(to: &current)
        return previous.actionName
    }

    public mutating func redo(current: inout BoardDocument) -> String? {
        guard let next = redoStack.popLast() else { return nil }
        undoStack.append(HistorySnapshot(from: current, actionName: next.actionName))
        next.apply(to: &current)
        return next.actionName
    }

    public mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
