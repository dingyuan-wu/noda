import CoreGraphics
import Foundation

public enum RenderStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case sketchy
    case architectural

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .sketchy: return "Sketchy"
        case .architectural: return "Architectural"
        }
    }

    public var chineseName: String {
        switch self {
        case .sketchy: return "手绘风格"
        case .architectural: return "精准架构"
        }
    }
}

public enum ElementKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case rectangle
    case roundedRectangle
    case ellipse
    case diamond
    case database
    case stickyNote
    case frame
    case text
    case arrow
    case line
    case freehand
    case image
    case mindMapNode
    case table

    public var id: String { rawValue }

    public var isConnector: Bool {
        self == .arrow || self == .line
    }

    public var isClosedShape: Bool {
        switch self {
        case .rectangle, .roundedRectangle, .ellipse, .diamond, .database, .stickyNote, .frame, .image, .mindMapNode, .table:
            return true
        case .text, .arrow, .line, .freehand:
            return false
        }
    }

    public var displayName: String {
        switch self {
        case .rectangle: return "Rectangle"
        case .roundedRectangle: return "Rounded Box"
        case .ellipse: return "Ellipse"
        case .diamond: return "Decision"
        case .database: return "Database"
        case .stickyNote: return "Sticky Note"
        case .frame: return "Group Frame"
        case .text: return "Text"
        case .arrow: return "Arrow"
        case .line: return "Line"
        case .freehand: return "Freehand"
        case .image: return "Image"
        case .mindMapNode: return "Mind Map Node"
        case .table: return "Table"
        }
    }

    public var chineseName: String {
        switch self {
        case .rectangle: return "矩形"
        case .roundedRectangle: return "圆角卡片"
        case .ellipse: return "椭圆"
        case .diamond: return "判断菱形"
        case .database: return "数据库"
        case .stickyNote: return "便签"
        case .frame: return "分组框"
        case .text: return "文本"
        case .arrow: return "箭头连线"
        case .line: return "直线"
        case .freehand: return "自由画笔"
        case .image: return "图片"
        case .mindMapNode: return "思维导图节点"
        case .table: return "表格"
        }
    }
}

public enum FillStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case hachure
    case crossHatch
    case solid
    case none

    public var id: String { rawValue }
}

public enum StrokeStyleKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case solid
    case dashed
    case dotted

    public var id: String { rawValue }
}

public enum ConnectorRouting: String, Codable, CaseIterable, Sendable, Identifiable {
    case straight
    case curved
    case orthogonal

    public var id: String { rawValue }
}

public enum ArrowHeadStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case none
    case openArrow
    case filledTriangle
    case dot

    public var id: String { rawValue }
}

public enum AnchorSide: String, Codable, CaseIterable, Sendable {
    case auto
    case top
    case right
    case bottom
    case left
}

public enum TextFontFamily: String, Codable, CaseIterable, Sendable, Identifiable {
    case auto
    case handDrawn
    case sans
    case mono

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .auto: return "跟随风格"
        case .handDrawn: return "手写体"
        case .sans: return "无衬线"
        case .mono: return "等宽代码"
        }
    }
}

public enum TextHorizontalAlignment: String, Codable, CaseIterable, Sendable, Identifiable {
    case left
    case center
    case right

    public var id: String { rawValue }
}

public enum TextVerticalAlignment: String, Codable, CaseIterable, Sendable, Identifiable {
    case top
    case middle
    case bottom

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .top: return "顶部对齐"
        case .middle: return "垂直居中"
        case .bottom: return "底部对齐"
        }
    }
}

public struct ElementBinding: Codable, Hashable, Sendable {
    public var elementID: UUID
    public var anchor: AnchorSide

    public init(elementID: UUID, anchor: AnchorSide = .auto) {
        self.elementID = elementID
        self.anchor = anchor
    }
}

public struct CanvasColor: Codable, Hashable, Sendable {
    public var hex: String

    public init(hex: String) {
        self.hex = hex.hasPrefix("#") ? hex.uppercased() : "#\(hex.uppercased())"
    }

    public init(r: Double, g: Double, b: Double, a: Double = 1.0) {
        let ri = Int(max(0, min(255, (r * 255).rounded())))
        let gi = Int(max(0, min(255, (g * 255).rounded())))
        let bi = Int(max(0, min(255, (b * 255).rounded())))
        let ai = Int(max(0, min(255, (a * 255).rounded())))
        if ai >= 255 {
            self.hex = String(format: "#%02X%02X%02X", ri, gi, bi)
        } else {
            self.hex = String(format: "#%02X%02X%02X%02X", ri, gi, bi, ai)
        }
    }

    public static let clear = CanvasColor(hex: "#00000000")
    public static let ink = CanvasColor(hex: "#1E1E24")
    public static let white = CanvasColor(hex: "#FFFFFF")
    public static let slate = CanvasColor(hex: "#475569")
    public static let red = CanvasColor(hex: "#E03131")
    public static let orange = CanvasColor(hex: "#E8590C")
    public static let amber = CanvasColor(hex: "#D97706")
    public static let green = CanvasColor(hex: "#2F9E44")
    public static let teal = CanvasColor(hex: "#0C8599")
    public static let blue = CanvasColor(hex: "#1971C2")
    public static let indigo = CanvasColor(hex: "#4263EB")
    public static let purple = CanvasColor(hex: "#7048E8")
    public static let pink = CanvasColor(hex: "#C2255C")

    public static let fillBlue = CanvasColor(hex: "#D0EBFF")
    public static let fillGreen = CanvasColor(hex: "#D3F9D8")
    public static let fillYellow = CanvasColor(hex: "#FFF3BF")
    public static let fillOrange = CanvasColor(hex: "#FFE8CC")
    public static let fillRed = CanvasColor(hex: "#FFE3E3")
    public static let fillPurple = CanvasColor(hex: "#E5DBFF")
    public static let fillTeal = CanvasColor(hex: "#C5F6FA")
    public static let fillSlate = CanvasColor(hex: "#F1F5F9")
    public static let fillWhite = CanvasColor(hex: "#FFFFFF")

    public static let strokePalette: [CanvasColor] = [
        .ink, .slate, .blue, .indigo, .purple, .teal, .green, .amber, .orange, .red, .pink, .white
    ]

    public static let fillPalette: [CanvasColor] = [
        .clear, .fillWhite, .fillSlate, .fillBlue, .fillTeal, .fillGreen, .fillYellow, .fillOrange, .fillRed, .fillPurple
    ]

    public var isClear: Bool {
        rgba.a <= 0.001
    }

    public var isDarkColor: Bool {
        let c = rgba
        let luminance = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        return luminance < 0.45
    }

    public var rgba: (r: Double, g: Double, b: Double, a: Double) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        switch cleaned.count {
        case 6:
            return (
                Double((int >> 16) & 0xFF) / 255.0,
                Double((int >> 8) & 0xFF) / 255.0,
                Double(int & 0xFF) / 255.0,
                1.0
            )
        case 8:
            return (
                Double((int >> 24) & 0xFF) / 255.0,
                Double((int >> 16) & 0xFF) / 255.0,
                Double((int >> 8) & 0xFF) / 255.0,
                Double(int & 0xFF) / 255.0
            )
        default:
            return (0.12, 0.12, 0.14, 1.0)
        }
    }

    public func cgColor(darkCanvas: Bool = false) -> CGColor {
        let c = rgba
        if darkCanvas && hex == CanvasColor.ink.hex {
            return CGColor(srgbRed: 0.93, green: 0.95, blue: 0.99, alpha: c.a)
        }
        return CGColor(srgbRed: c.r, green: c.g, blue: c.b, alpha: c.a)
    }

    public func cgColor(darkMode: Bool) -> CGColor {
        cgColor(darkCanvas: darkMode)
    }

    /// Gently lifts saturated low-luminance hues when rendered on dark canvases (Midnight / Blueprint)
    /// so canvas rendering and inline text editing stay visually identical and legible.
    public func readableCGColor(darkCanvas: Bool) -> CGColor {
        let base = cgColor(darkCanvas: darkCanvas)
        guard darkCanvas, hex != CanvasColor.ink.hex else { return base }
        let c = rgba
        let luminance = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
        guard luminance < 0.45 else { return base }
        let lift = min(0.55, (0.48 - luminance) * 1.15)
        let r = min(1.0, c.r + (1.0 - c.r) * lift)
        let g = min(1.0, c.g + (1.0 - c.g) * lift)
        let b = min(1.0, c.b + (1.0 - c.b) * lift)
        return CGColor(srgbRed: r, green: g, blue: b, alpha: c.a)
    }
}

public struct CanvasElement: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var kind: ElementKind
    public var frame: Rect2D
    /// Used by `.line`, `.arrow`, and `.freehand` in world coordinates.
    public var points: [Point2D]
    public var text: String
    public var fontSize: Double
    public var isBold: Bool
    public var fontFamily: TextFontFamily
    public var textAlignment: TextHorizontalAlignment
    public var textVerticalAlignment: TextVerticalAlignment
    /// Optional explicit text color; when `nil`, text inherits `strokeColor` for backward compatibility.
    public var textColor: CanvasColor?
    public var strokeColor: CanvasColor
    public var fillColor: CanvasColor
    public var fillStyle: FillStyle
    public var strokeWidth: Double
    public var strokeStyle: StrokeStyleKind
    /// 0.0 = architectural crisp, 1.0 = classic Excalidraw sketch, 2.0 = expressive doodle
    public var roughness: Double
    public var opacity: Double
    public var rotation: Double
    public var cornerRadius: Double
    public var seed: UInt64
    public var zIndex: Int
    public var isLocked: Bool
    /// Ordered nested group hierarchy (innermost first, outermost last).
    public var groupIDs: [UUID]
    /// Optional container/frame parent element ID for nested layouts.
    public var parentID: UUID?
    /// Convenience accessor for the outermost group ID (backward-compatible with legacy single `groupID`).
    public var groupID: UUID? {
        get { groupIDs.last }
        set {
            if let value = newValue {
                if groupIDs.last != value {
                    groupIDs = [value]
                }
            } else {
                groupIDs.removeAll()
            }
        }
    }
    public var startBinding: ElementBinding?
    public var endBinding: ElementBinding?
    public var routing: ConnectorRouting
    public var startArrowHead: ArrowHeadStyle
    public var endArrowHead: ArrowHeadStyle
    public var tags: [String]
    /// Legacy inline image bytes (auto-migrated to `BoardDocument.assets[assetID]` on load).
    public var imageData: Data?
    /// Deduplicated binary asset reference into `BoardDocument.assets`.
    public var assetID: UUID?
    /// Optional SF Symbol icon badge rendered on shapes (architecture library nodes).
    public var iconName: String?
    /// Semantic role for AI understanding, architecture linting, and smart filtering.
    public var semanticRole: SemanticRole?
    /// Rich hidden/collapsible specification notes attached to this node (searchable & AI-readable).
    public var notes: String
    /// Optional clickable URL (GitHub PR, doc, file path).
    public var linkURL: String?
    /// Extensible typed metadata bag for plugins, Skills, and MCP agents.
    public var metadata: [String: JSONValue]
    /// Structured grid data for `.table` elements.
    public var tableData: TableData?
    /// Mind map tree metadata for `.mindMapNode` elements.
    public var mindMapParentID: UUID?
    public var mindMapLevel: Int
    public var isMindMapCollapsed: Bool
    public var mindMapLayout: MindMapLayoutStyle?

    public init(
        id: UUID = UUID(),
        kind: ElementKind,
        frame: Rect2D,
        points: [Point2D] = [],
        text: String = "",
        fontSize: Double = 16,
        isBold: Bool = false,
        fontFamily: TextFontFamily = .auto,
        textAlignment: TextHorizontalAlignment = .center,
        textVerticalAlignment: TextVerticalAlignment = .middle,
        textColor: CanvasColor? = nil,
        strokeColor: CanvasColor = .ink,
        fillColor: CanvasColor = .clear,
        fillStyle: FillStyle = .hachure,
        strokeWidth: Double = 2.0,
        strokeStyle: StrokeStyleKind = .solid,
        roughness: Double = 1.0,
        opacity: Double = 1.0,
        rotation: Double = 0.0,
        cornerRadius: Double = 10,
        seed: UInt64? = nil,
        zIndex: Int = 0,
        isLocked: Bool = false,
        groupID: UUID? = nil,
        groupIDs: [UUID]? = nil,
        parentID: UUID? = nil,
        startBinding: ElementBinding? = nil,
        endBinding: ElementBinding? = nil,
        routing: ConnectorRouting = .curved,
        startArrowHead: ArrowHeadStyle = .none,
        endArrowHead: ArrowHeadStyle = .openArrow,
        tags: [String] = [],
        imageData: Data? = nil,
        assetID: UUID? = nil,
        iconName: String? = nil,
        semanticRole: SemanticRole? = nil,
        notes: String = "",
        linkURL: String? = nil,
        metadata: [String: JSONValue] = [:],
        tableData: TableData? = nil,
        mindMapParentID: UUID? = nil,
        mindMapLevel: Int = 0,
        isMindMapCollapsed: Bool = false,
        mindMapLayout: MindMapLayoutStyle? = nil
    ) {
        self.id = id
        self.kind = kind
        self.frame = frame.standardized
        self.points = points
        self.text = text
        self.fontSize = fontSize
        self.isBold = isBold
        self.fontFamily = fontFamily
        self.textAlignment = (kind == .text || kind == .frame) ? .left : textAlignment
        self.textVerticalAlignment = textVerticalAlignment
        self.textColor = textColor
        self.strokeColor = strokeColor
        self.fillColor = fillColor
        self.fillStyle = fillStyle
        self.strokeWidth = strokeWidth
        self.strokeStyle = strokeStyle
        self.roughness = roughness
        self.opacity = opacity
        self.rotation = rotation
        self.cornerRadius = cornerRadius
        self.seed = seed ?? UInt64(bitPattern: Int64(id.uuidString.hashValue))
        self.zIndex = zIndex
        self.isLocked = isLocked
        self.groupIDs = groupIDs ?? (groupID.map { [$0] } ?? [])
        self.parentID = parentID
        self.startBinding = startBinding
        self.endBinding = endBinding
        self.routing = routing
        self.startArrowHead = startArrowHead
        self.endArrowHead = kind == .arrow ? endArrowHead : .none
        self.tags = tags
        self.imageData = imageData
        self.assetID = assetID
        self.iconName = iconName
        self.semanticRole = semanticRole
        self.notes = notes
        self.linkURL = linkURL
        self.metadata = metadata
        self.tableData = tableData ?? (kind == .table ? TableData() : nil)
        self.mindMapParentID = mindMapParentID
        self.mindMapLevel = mindMapLevel
        self.isMindMapCollapsed = isMindMapCollapsed
        self.mindMapLayout = mindMapLayout
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, frame, points, text, fontSize, isBold, fontFamily
        case textAlignment, textVerticalAlignment, textColor
        case strokeColor, fillColor, fillStyle, strokeWidth, strokeStyle
        case roughness, opacity, rotation, cornerRadius, seed, zIndex, isLocked
        case groupID, groupIDs, parentID
        case startBinding, endBinding, routing, startArrowHead, endArrowHead
        case tags, imageData, assetID, iconName, semanticRole, notes, linkURL
        case metadata, tableData, mindMapParentID, mindMapLevel, isMindMapCollapsed, mindMapLayout
    }

    // Backward- & forward-compatible decoding for older and newer `.noda` files
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        kind = try c.decode(ElementKind.self, forKey: .kind)
        frame = try c.decode(Rect2D.self, forKey: .frame)
        points = try c.decodeIfPresent([Point2D].self, forKey: .points) ?? []
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 16
        isBold = try c.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        fontFamily = (try? c.decodeIfPresent(TextFontFamily.self, forKey: .fontFamily)) ?? .auto
        textAlignment = (try? c.decodeIfPresent(TextHorizontalAlignment.self, forKey: .textAlignment))
            ?? ((kind == .text || kind == .frame) ? .left : .center)
        textVerticalAlignment = (try? c.decodeIfPresent(TextVerticalAlignment.self, forKey: .textVerticalAlignment)) ?? .middle
        textColor = try c.decodeIfPresent(CanvasColor.self, forKey: .textColor)
        strokeColor = try c.decodeIfPresent(CanvasColor.self, forKey: .strokeColor) ?? .ink
        fillColor = try c.decodeIfPresent(CanvasColor.self, forKey: .fillColor) ?? .clear
        fillStyle = (try? c.decodeIfPresent(FillStyle.self, forKey: .fillStyle)) ?? .hachure
        strokeWidth = try c.decodeIfPresent(Double.self, forKey: .strokeWidth) ?? 2.0
        strokeStyle = (try? c.decodeIfPresent(StrokeStyleKind.self, forKey: .strokeStyle)) ?? .solid
        roughness = try c.decodeIfPresent(Double.self, forKey: .roughness) ?? 1.0
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1.0
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation) ?? 0.0
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius) ?? 10
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? 1
        zIndex = try c.decodeIfPresent(Int.self, forKey: .zIndex) ?? 0
        isLocked = try c.decodeIfPresent(Bool.self, forKey: .isLocked) ?? false
        if let decodedGroupIDs = try c.decodeIfPresent([UUID].self, forKey: .groupIDs) {
            groupIDs = decodedGroupIDs
        } else if let legacyGroupID = try c.decodeIfPresent(UUID.self, forKey: .groupID) {
            groupIDs = [legacyGroupID]
        } else {
            groupIDs = []
        }
        parentID = try c.decodeIfPresent(UUID.self, forKey: .parentID)
        startBinding = try c.decodeIfPresent(ElementBinding.self, forKey: .startBinding)
        endBinding = try c.decodeIfPresent(ElementBinding.self, forKey: .endBinding)
        routing = (try? c.decodeIfPresent(ConnectorRouting.self, forKey: .routing)) ?? .curved
        startArrowHead = (try? c.decodeIfPresent(ArrowHeadStyle.self, forKey: .startArrowHead)) ?? .none
        endArrowHead = (try? c.decodeIfPresent(ArrowHeadStyle.self, forKey: .endArrowHead)) ?? (kind == .arrow ? .openArrow : .none)
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        imageData = try c.decodeIfPresent(Data.self, forKey: .imageData)
        assetID = try c.decodeIfPresent(UUID.self, forKey: .assetID)
        iconName = try c.decodeIfPresent(String.self, forKey: .iconName)
        semanticRole = (try? c.decodeIfPresent(SemanticRole.self, forKey: .semanticRole)) ?? nil
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        linkURL = try c.decodeIfPresent(String.self, forKey: .linkURL)
        metadata = try c.decodeIfPresent([String: JSONValue].self, forKey: .metadata) ?? [:]
        tableData = try c.decodeIfPresent(TableData.self, forKey: .tableData) ?? (kind == .table ? TableData() : nil)
        mindMapParentID = try c.decodeIfPresent(UUID.self, forKey: .mindMapParentID)
        mindMapLevel = try c.decodeIfPresent(Int.self, forKey: .mindMapLevel) ?? 0
        isMindMapCollapsed = try c.decodeIfPresent(Bool.self, forKey: .isMindMapCollapsed) ?? false
        mindMapLayout = (try? c.decodeIfPresent(MindMapLayoutStyle.self, forKey: .mindMapLayout)) ?? nil
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(kind, forKey: .kind)
        try c.encode(frame, forKey: .frame)
        try c.encode(points, forKey: .points)
        try c.encode(text, forKey: .text)
        try c.encode(fontSize, forKey: .fontSize)
        try c.encode(isBold, forKey: .isBold)
        try c.encode(fontFamily, forKey: .fontFamily)
        try c.encode(textAlignment, forKey: .textAlignment)
        try c.encode(textVerticalAlignment, forKey: .textVerticalAlignment)
        try c.encodeIfPresent(textColor, forKey: .textColor)
        try c.encode(strokeColor, forKey: .strokeColor)
        try c.encode(fillColor, forKey: .fillColor)
        try c.encode(fillStyle, forKey: .fillStyle)
        try c.encode(strokeWidth, forKey: .strokeWidth)
        try c.encode(strokeStyle, forKey: .strokeStyle)
        try c.encode(roughness, forKey: .roughness)
        try c.encode(opacity, forKey: .opacity)
        try c.encode(rotation, forKey: .rotation)
        try c.encode(cornerRadius, forKey: .cornerRadius)
        try c.encode(seed, forKey: .seed)
        try c.encode(zIndex, forKey: .zIndex)
        try c.encode(isLocked, forKey: .isLocked)
        if !groupIDs.isEmpty {
            try c.encode(groupIDs, forKey: .groupIDs)
            try c.encodeIfPresent(groupIDs.last, forKey: .groupID)
        }
        try c.encodeIfPresent(parentID, forKey: .parentID)
        try c.encodeIfPresent(startBinding, forKey: .startBinding)
        try c.encodeIfPresent(endBinding, forKey: .endBinding)
        try c.encode(routing, forKey: .routing)
        try c.encode(startArrowHead, forKey: .startArrowHead)
        try c.encode(endArrowHead, forKey: .endArrowHead)
        try c.encode(tags, forKey: .tags)
        try c.encodeIfPresent(imageData, forKey: .imageData)
        try c.encodeIfPresent(assetID, forKey: .assetID)
        try c.encodeIfPresent(iconName, forKey: .iconName)
        try c.encodeIfPresent(semanticRole, forKey: .semanticRole)
        try c.encode(notes, forKey: .notes)
        try c.encodeIfPresent(linkURL, forKey: .linkURL)
        try c.encode(metadata, forKey: .metadata)
        try c.encodeIfPresent(tableData, forKey: .tableData)
        try c.encodeIfPresent(mindMapParentID, forKey: .mindMapParentID)
        try c.encode(mindMapLevel, forKey: .mindMapLevel)
        try c.encode(isMindMapCollapsed, forKey: .isMindMapCollapsed)
        try c.encodeIfPresent(mindMapLayout, forKey: .mindMapLayout)
    }

    public var boundingBox: Rect2D {
        if (kind == .freehand || kind.isConnector), !points.isEmpty {
            let xs = points.map(\.x)
            let ys = points.map(\.y)
            if let minX = xs.min(), let maxX = xs.max(), let minY = ys.min(), let maxY = ys.max() {
                return Rect2D(x: minX, y: minY, width: max(maxX - minX, 4), height: max(maxY - minY, 4))
            }
        }
        return frame.standardized
    }

    public func anchorPoint(for side: AnchorSide, toward target: Point2D? = nil) -> Point2D {
        let r = boundingBox
        switch side {
        case .top: return Point2D(x: r.midX, y: r.minY)
        case .right: return Point2D(x: r.maxX, y: r.midY)
        case .bottom: return Point2D(x: r.midX, y: r.maxY)
        case .left: return Point2D(x: r.minX, y: r.midY)
        case .auto:
            guard let target else { return r.center }
            let dx = target.x - r.midX
            let dy = target.y - r.midY
            if abs(dx) * max(r.height, 1) > abs(dy) * max(r.width, 1) {
                return dx >= 0 ? Point2D(x: r.maxX, y: r.midY) : Point2D(x: r.minX, y: r.midY)
            } else {
                return dy >= 0 ? Point2D(x: r.midX, y: r.maxY) : Point2D(x: r.midX, y: r.minY)
            }
        }
    }

    public mutating func translate(dx: Double, dy: Double) {
        frame.x += dx
        frame.y += dy
        if !points.isEmpty {
            points = points.map { $0.offsetBy(dx: dx, dy: dy) }
        }
    }
}
