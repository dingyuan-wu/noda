import Foundation

public enum CanvasBackground: String, Codable, CaseIterable, Sendable, Identifiable {
    case dots
    case grid
    case isometric
    case lined
    case plain

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dots: return "Dot Grid"
        case .grid: return "Graph Grid"
        case .isometric: return "Isometric"
        case .lined: return "Notebook"
        case .plain: return "Plain"
        }
    }

    public var chineseName: String {
        switch self {
        case .dots: return "点阵"
        case .grid: return "方格"
        case .isometric: return "等距"
        case .lined: return "横线"
        case .plain: return "纯色"
        }
    }
}

public enum CanvasThemePreset: String, Codable, CaseIterable, Sendable, Identifiable {
    case adaptive
    case paper
    case pureWhite
    case sage
    case mist
    case blueprint
    case midnight
    case custom

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .adaptive: return "跟随系统"
        case .paper: return "暖纸白"
        case .pureWhite: return "纯净白"
        case .sage: return "护眼青"
        case .mist: return "晴空蓝"
        case .blueprint: return "工程蓝图"
        case .midnight: return "暗夜深空"
        case .custom: return "自定义"
        }
    }

    public var backgroundColor: CanvasColor? {
        switch self {
        case .adaptive, .custom: return nil
        case .paper: return CanvasColor(hex: "#FAF7F2")
        case .pureWhite: return CanvasColor(hex: "#FFFFFF")
        case .sage: return CanvasColor(hex: "#F2F7F4")
        case .mist: return CanvasColor(hex: "#F2F6FC")
        case .blueprint: return CanvasColor(hex: "#0F2744")
        case .midnight: return CanvasColor(hex: "#12141B")
        }
    }

    public var gridTintHex: String? {
        switch self {
        case .blueprint: return "#60A5FA"
        case .midnight: return "#CBD5E1"
        case .paper: return "#8B7355"
        default: return nil
        }
    }
}

public struct ViewportState: Codable, Hashable, Sendable {
    public var offset: Point2D
    public var zoom: Double

    public static let `default` = ViewportState(offset: .zero, zoom: 1.0)

    public init(offset: Point2D = .zero, zoom: Double = 1.0) {
        self.offset = offset
        self.zoom = max(0.1, min(zoom, 8.0))
    }

    public func screenPoint(from world: Point2D) -> Point2D {
        Point2D(x: world.x * zoom + offset.x, y: world.y * zoom + offset.y)
    }

    public func worldPoint(from screen: Point2D) -> Point2D {
        Point2D(x: (screen.x - offset.x) / zoom, y: (screen.y - offset.y) / zoom)
    }
}

/// Forward-compatible element container: decodes known `CanvasElement` entries while preserving
/// unknown future element kinds verbatim as `JSONValue` so older app versions never fail to open newer files.
private enum LossyCanvasElement: Codable, Sendable {
    case known(CanvasElement)
    case unknown(JSONValue)

    init(from decoder: Decoder) throws {
        if let known = try? CanvasElement(from: decoder) {
            self = .known(known)
        } else {
            let raw = try JSONValue(from: decoder)
            self = .unknown(raw)
        }
    }

    func encode(to encoder: Encoder) throws {
        switch self {
        case .known(let el): try el.encode(to: encoder)
        case .unknown(let raw): try raw.encode(to: encoder)
        }
    }
}

public struct BoardPage: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var elements: [CanvasElement]
    public var viewport: ViewportState
    /// Page-level extensible metadata (e.g., presentation order, page notes, AI context).
    public var metadata: [String: JSONValue]
    /// Preserved raw JSON objects for elements whose `kind` comes from a newer app version.
    public var unknownElements: [JSONValue]

    public init(
        id: UUID = UUID(),
        name: String = "画布 1",
        elements: [CanvasElement] = [],
        viewport: ViewportState = .default,
        metadata: [String: JSONValue] = [:],
        unknownElements: [JSONValue] = []
    ) {
        self.id = id
        self.name = name
        self.elements = elements
        self.viewport = viewport
        self.metadata = metadata
        self.unknownElements = unknownElements
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, elements, viewport, metadata
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "画布 1"
        viewport = try c.decodeIfPresent(ViewportState.self, forKey: .viewport) ?? .default
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]

        let decoded = try c.decodeIfPresent([LossyCanvasElement].self, forKey: .elements) ?? []
        var known: [CanvasElement] = []
        var unknown: [JSONValue] = []
        for item in decoded {
            switch item {
            case .known(let el): known.append(el)
            case .unknown(let raw): unknown.append(raw)
            }
        }
        elements = known
        unknownElements = unknown
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        let combined: [LossyCanvasElement] = elements.map { .known($0) } + unknownElements.map { .unknown($0) }
        try c.encode(combined, forKey: .elements)
        try c.encode(viewport, forKey: .viewport)
        if !metadata.isEmpty {
            try c.encode(metadata, forKey: .metadata)
        }
    }
}

public struct BoardDocument: Codable, Hashable, Sendable, Identifiable {
    public static let currentSchemaVersion = 3
    public static let fileExtension = "noda"

    public var schemaVersion: Int
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    public var renderStyle: RenderStyle
    public var background: CanvasBackground
    public var themePreset: CanvasThemePreset
    public var customBackgroundColor: CanvasColor
    public var gridOpacity: Double
    public var gridSize: Double
    public var snapToGrid: Bool
    public var pages: [BoardPage]
    public var activePageID: UUID
    /// Deduplicated binary asset store (keyed by asset UUID).
    public var assets: [UUID: BoardAsset]
    /// Document-level extensible metadata (e.g., linked repo, AI context, tags).
    public var metadata: [String: JSONValue]

    public init(
        id: UUID = UUID(),
        title: String = "未命名画板",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        renderStyle: RenderStyle = .sketchy,
        background: CanvasBackground = .dots,
        themePreset: CanvasThemePreset = .paper,
        customBackgroundColor: CanvasColor = CanvasColor(hex: "#FAF7F2"),
        gridOpacity: Double = 0.20,
        gridSize: Double = 24,
        snapToGrid: Bool = false,
        elements: [CanvasElement] = [],
        viewport: ViewportState = .default,
        pages: [BoardPage]? = nil,
        activePageID: UUID? = nil,
        assets: [UUID: BoardAsset] = [:],
        metadata: [String: JSONValue] = [:]
    ) {
        self.schemaVersion = Self.currentSchemaVersion
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.renderStyle = renderStyle
        self.background = background
        self.themePreset = themePreset
        self.customBackgroundColor = customBackgroundColor
        self.gridOpacity = gridOpacity
        self.gridSize = gridSize
        self.snapToGrid = snapToGrid
        self.assets = assets
        self.metadata = metadata
        if let pages, !pages.isEmpty {
            self.pages = pages
            self.activePageID = activePageID ?? pages[0].id
        } else {
            let initialPage = BoardPage(name: "主画布", elements: elements, viewport: viewport)
            self.pages = [initialPage]
            self.activePageID = initialPage.id
        }
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, id, title, createdAt, updatedAt
        case renderStyle, background, themePreset, customBackgroundColor
        case gridOpacity, gridSize, snapToGrid
        case pages, activePageID, assets, metadata
        // Legacy v1 keys
        case elements, viewport
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        id = try c.decode(UUID.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled Board"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        renderStyle = (try? c.decodeIfPresent(RenderStyle.self, forKey: .renderStyle)) ?? .sketchy
        background = (try? c.decodeIfPresent(CanvasBackground.self, forKey: .background)) ?? .dots
        themePreset = (try? c.decodeIfPresent(CanvasThemePreset.self, forKey: .themePreset)) ?? .paper
        customBackgroundColor = try c.decodeIfPresent(CanvasColor.self, forKey: .customBackgroundColor) ?? CanvasColor(hex: "#FAF7F2")
        gridOpacity = try c.decodeIfPresent(Double.self, forKey: .gridOpacity) ?? 0.20
        gridSize = try c.decodeIfPresent(Double.self, forKey: .gridSize) ?? 24
        snapToGrid = try c.decodeIfPresent(Bool.self, forKey: .snapToGrid) ?? false
        assets = try c.decodeIfPresent([UUID: BoardAsset].self, forKey: .assets) ?? [:]
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]

        if let decodedPages = try c.decodeIfPresent([BoardPage].self, forKey: .pages), !decodedPages.isEmpty {
            pages = decodedPages
            let requested = try c.decodeIfPresent(UUID.self, forKey: .activePageID)
            activePageID = decodedPages.contains(where: { $0.id == requested }) ? requested! : decodedPages[0].id
        } else {
            let legacyDecoded = try c.decodeIfPresent([LossyCanvasElement].self, forKey: .elements) ?? []
            var legacyElements: [CanvasElement] = []
            var legacyUnknown: [JSONValue] = []
            for item in legacyDecoded {
                switch item {
                case .known(let el): legacyElements.append(el)
                case .unknown(let raw): legacyUnknown.append(raw)
                }
            }
            let legacyViewport = try c.decodeIfPresent(ViewportState.self, forKey: .viewport) ?? .default
            let page = BoardPage(name: "主画布", elements: legacyElements, viewport: legacyViewport, unknownElements: legacyUnknown)
            pages = [page]
            activePageID = page.id
        }
        migrateInlineImagesToAssetStore()
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.currentSchemaVersion, forKey: .schemaVersion)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
        try c.encode(renderStyle, forKey: .renderStyle)
        try c.encode(background, forKey: .background)
        try c.encode(themePreset, forKey: .themePreset)
        try c.encode(customBackgroundColor, forKey: .customBackgroundColor)
        try c.encode(gridOpacity, forKey: .gridOpacity)
        try c.encode(gridSize, forKey: .gridSize)
        try c.encode(snapToGrid, forKey: .snapToGrid)
        try c.encode(pages, forKey: .pages)
        try c.encode(activePageID, forKey: .activePageID)
        try c.encode(assets, forKey: .assets)
        try c.encode(metadata, forKey: .metadata)
    }

    /// Registers a binary asset with SHA-256 deduplication and returns its canonical UUID.
    @discardableResult
    public mutating func registerAsset(data: Data, mimeType: String = "image/png", pixelWidth: Int? = nil, pixelHeight: Int? = nil) -> UUID {
        let candidate = BoardAsset(mimeType: mimeType, pixelWidth: pixelWidth, pixelHeight: pixelHeight, data: data)
        if let existing = assets.values.first(where: { $0.sha256 == candidate.sha256 }) {
            return existing.id
        }
        assets[candidate.id] = candidate
        return candidate.id
    }

    public func resolvedImageData(for element: CanvasElement) -> Data? {
        if let aid = element.assetID, let asset = assets[aid] {
            return asset.data
        }
        return element.imageData
    }

    /// Migrates any legacy inline `element.imageData` into `assets` so copies & undo stay lightweight.
    public mutating func migrateInlineImagesToAssetStore() {
        for pIdx in pages.indices {
            for eIdx in pages[pIdx].elements.indices {
                if pages[pIdx].elements[eIdx].assetID == nil,
                   let legacyData = pages[pIdx].elements[eIdx].imageData {
                    let aid = registerAsset(data: legacyData)
                    pages[pIdx].elements[eIdx].assetID = aid
                    pages[pIdx].elements[eIdx].imageData = nil
                }
            }
        }
    }

    /// Garbage-collects unreferenced assets across all pages.
    public mutating func pruneUnusedAssets() {
        let referenced = Set(pages.flatMap(\.elements).compactMap(\.assetID))
        assets = assets.filter { referenced.contains($0.key) }
    }

    public var activePageIndex: Int {
        pages.firstIndex(where: { $0.id == activePageID }) ?? 0
    }

    public var elements: [CanvasElement] {
        get {
            guard !pages.isEmpty else { return [] }
            return pages[activePageIndex].elements
        }
        set {
            if pages.isEmpty {
                let p = BoardPage(name: "主画布", elements: newValue)
                pages = [p]
                activePageID = p.id
            } else {
                pages[activePageIndex].elements = newValue
            }
        }
    }

    public var viewport: ViewportState {
        get {
            guard !pages.isEmpty else { return .default }
            return pages[activePageIndex].viewport
        }
        set {
            if !pages.isEmpty {
                pages[activePageIndex].viewport = newValue
            }
        }
    }

    public var allElementsAcrossPages: [(page: BoardPage, element: CanvasElement)] {
        pages.flatMap { page in page.elements.map { (page, $0) } }
    }

    public var sortedElements: [CanvasElement] {
        elements.sorted { $0.zIndex < $1.zIndex }
    }

    public func element(withID id: UUID) -> CanvasElement? {
        elements.first { $0.id == id }
    }

    public var contentBounds: Rect2D? {
        guard let first = elements.first else { return nil }
        return elements.dropFirst().reduce(first.boundingBox) { $0.union($1.boundingBox) }
    }

    public func resolvedBackgroundColor(systemDarkMode: Bool) -> CanvasColor {
        switch themePreset {
        case .adaptive:
            return systemDarkMode ? CanvasColor(hex: "#14161D") : CanvasColor(hex: "#FBFBFE")
        case .custom:
            return customBackgroundColor
        default:
            return themePreset.backgroundColor ?? CanvasColor(hex: "#FAF7F2")
        }
    }

    public func encodeJSON() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    public static func decodeJSON(from data: Data) throws -> BoardDocument {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(BoardDocument.self, from: data)
    }

    public static func sampleWelcomeBoard() -> BoardDocument {
        let frame = CanvasElement(
            kind: .frame,
            frame: Rect2D(x: 40, y: 95, width: 830, height: 390),
            text: "Noda Native Architecture",
            fontSize: 13,
            strokeColor: .slate,
            fillColor: .fillSlate,
            fillStyle: .solid,
            strokeWidth: 1.5,
            strokeStyle: .dashed,
            roughness: 0.6,
            opacity: 0.45,
            zIndex: 0,
            tags: ["overview"]
        )
        let userNode = CanvasElement(
            kind: .roundedRectangle,
            frame: Rect2D(x: 80, y: 180, width: 178, height: 78),
            text: "macOS 26 Client\nSwift + Liquid Glass",
            strokeColor: .indigo,
            fillColor: .fillBlue,
            fillStyle: .hachure,
            zIndex: 1,
            tags: ["frontend", "macos"],
            iconName: "macwindow"
        )
        let engineNode = CanvasElement(
            kind: .rectangle,
            frame: Rect2D(x: 345, y: 170, width: 205, height: 96),
            text: "Noda Canvas Engine\n手绘 ↔ 精准架构",
            strokeColor: .ink,
            fillColor: .fillYellow,
            fillStyle: .hachure,
            zIndex: 2,
            tags: ["core", "render"],
            iconName: "scribble.variable"
        )
        let aiNode = CanvasElement(
            kind: .diamond,
            frame: Rect2D(x: 640, y: 162, width: 192, height: 112),
            text: "DeepSeek Flash\n& Skills AI",
            strokeColor: .purple,
            fillColor: .fillPurple,
            fillStyle: .hachure,
            zIndex: 3,
            tags: ["ai", "skills", "mermaid"],
            iconName: "sparkles"
        )
        let dbNode = CanvasElement(
            kind: .database,
            frame: Rect2D(x: 370, y: 362, width: 156, height: 90),
            text: "Local .noda\n& .excalidraw",
            strokeColor: .green,
            fillColor: .fillGreen,
            fillStyle: .hachure,
            zIndex: 4,
            tags: ["storage", "local-first"]
        )
        let note = CanvasElement(
            kind: .stickyNote,
            frame: Rect2D(x: 80, y: 342, width: 218, height: 116),
            text: "快捷上手：\n⌘F 搜索节点与跨画板\n⌘K 命令面板  ⇧⌘A AI + Skills\n⌘V 粘贴截图  Space 拖动画布",
            fontSize: 12.5,
            strokeColor: .amber,
            fillColor: .fillYellow,
            fillStyle: .solid,
            zIndex: 5,
            tags: ["tips"]
        )
        let arrow1 = CanvasElement(
            kind: .arrow,
            frame: .zero,
            points: [userNode.anchorPoint(for: .right), engineNode.anchorPoint(for: .left)],
            text: "120Hz",
            fontSize: 12,
            strokeColor: .ink,
            zIndex: 6,
            startBinding: ElementBinding(elementID: userNode.id, anchor: .right),
            endBinding: ElementBinding(elementID: engineNode.id, anchor: .left),
            routing: .curved
        )
        let arrow2 = CanvasElement(
            kind: .arrow,
            frame: .zero,
            points: [engineNode.anchorPoint(for: .right), aiNode.anchorPoint(for: .left)],
            text: "Skills + Mermaid",
            fontSize: 12,
            strokeColor: .purple,
            zIndex: 7,
            startBinding: ElementBinding(elementID: engineNode.id, anchor: .right),
            endBinding: ElementBinding(elementID: aiNode.id, anchor: .left),
            routing: .curved
        )
        let arrow3 = CanvasElement(
            kind: .arrow,
            frame: .zero,
            points: [engineNode.anchorPoint(for: .bottom), dbNode.anchorPoint(for: .top)],
            text: "Local JSON",
            fontSize: 12,
            strokeColor: .green,
            zIndex: 8,
            startBinding: ElementBinding(elementID: engineNode.id, anchor: .bottom),
            endBinding: ElementBinding(elementID: dbNode.id, anchor: .top),
            routing: .straight
        )

        let page1 = BoardPage(
            name: "架构总览",
            elements: [frame, userNode, engineNode, aiNode, dbNode, note, arrow1, arrow2, arrow3],
            viewport: ViewportState(offset: Point2D(x: 90, y: 40), zoom: 1.0)
        )
        let page2 = BoardPage(
            name: "草稿页",
            elements: [],
            viewport: ViewportState(offset: Point2D(x: 90, y: 40), zoom: 1.0)
        )

        return BoardDocument(
            title: "欢迎使用诺达画板",
            renderStyle: .sketchy,
            background: .dots,
            themePreset: .paper,
            pages: [page1, page2],
            activePageID: page1.id
        )
    }
}
