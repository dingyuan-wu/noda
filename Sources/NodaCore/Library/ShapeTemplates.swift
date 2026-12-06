import Foundation

public struct ShapeTemplate: Identifiable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var category: String
    public var iconName: String
    public var kind: ElementKind
    public var defaultText: String
    public var size: Size2D
    public var strokeColor: CanvasColor
    public var fillColor: CanvasColor
    public var tags: [String]

    public func instantiate(at center: Point2D, renderStyle: RenderStyle, zIndex: Int) -> CanvasElement {
        CanvasElement(
            kind: kind,
            frame: Rect2D(
                x: center.x - size.width / 2,
                y: center.y - size.height / 2,
                width: size.width,
                height: size.height
            ),
            text: defaultText,
            fontSize: kind == .stickyNote ? 13 : 15,
            strokeColor: strokeColor,
            fillColor: fillColor,
            fillStyle: (kind == .stickyNote || kind == .frame || renderStyle == .architectural) ? .solid : .hachure,
            strokeWidth: kind == .frame ? 1.5 : 2.0,
            strokeStyle: kind == .frame ? .dashed : .solid,
            roughness: renderStyle == .architectural ? 0.0 : (kind == .frame ? 0.6 : 1.0),
            opacity: kind == .frame ? 0.5 : 1.0,
            zIndex: zIndex,
            tags: tags,
            iconName: kind == .stickyNote || kind == .frame ? nil : iconName
        )
    }

    public static let library: [ShapeTemplate] = [
        // Architecture
        ShapeTemplate(id: "tpl-client", name: "客户端 / App", category: "架构组件", iconName: "laptopcomputer", kind: .roundedRectangle, defaultText: "Client App", size: Size2D(width: 156, height: 68), strokeColor: .indigo, fillColor: .fillBlue, tags: ["client"]),
        ShapeTemplate(id: "tpl-gateway", name: "API 网关", category: "架构组件", iconName: "network", kind: .rectangle, defaultText: "API Gateway", size: Size2D(width: 164, height: 68), strokeColor: .blue, fillColor: .fillTeal, tags: ["gateway", "edge"]),
        ShapeTemplate(id: "tpl-service", name: "微服务节点", category: "架构组件", iconName: "cube.transparent", kind: .roundedRectangle, defaultText: "Microservice", size: Size2D(width: 164, height: 72), strokeColor: .ink, fillColor: .fillWhite, tags: ["service"]),
        ShapeTemplate(id: "tpl-lb", name: "负载均衡", category: "架构组件", iconName: "arrow.triangle.branch", kind: .diamond, defaultText: "Load\nBalancer", size: Size2D(width: 150, height: 96), strokeColor: .teal, fillColor: .fillTeal, tags: ["lb", "infra"]),
        ShapeTemplate(id: "tpl-db", name: "关系数据库", category: "数据与中间件", iconName: "cylinder", kind: .database, defaultText: "PostgreSQL", size: Size2D(width: 146, height: 88), strokeColor: .green, fillColor: .fillGreen, tags: ["database", "sql"]),
        ShapeTemplate(id: "tpl-cache", name: "Redis 缓存", category: "数据与中间件", iconName: "bolt.fill", kind: .database, defaultText: "Redis Cache", size: Size2D(width: 146, height: 84), strokeColor: .red, fillColor: .fillRed, tags: ["cache", "redis"]),
        ShapeTemplate(id: "tpl-queue", name: "消息队列", category: "数据与中间件", iconName: "tray.2.fill", kind: .roundedRectangle, defaultText: "Kafka Queue", size: Size2D(width: 164, height: 64), strokeColor: .orange, fillColor: .fillOrange, tags: ["queue", "async"]),
        ShapeTemplate(id: "tpl-llm", name: "AI / LLM Agent", category: "AI & 工作流", iconName: "sparkles", kind: .roundedRectangle, defaultText: "LLM Agent", size: Size2D(width: 170, height: 74), strokeColor: .purple, fillColor: .fillPurple, tags: ["ai", "llm"]),
        ShapeTemplate(id: "tpl-vector", name: "向量数据库", category: "AI & 工作流", iconName: "circle.hexagongrid", kind: .database, defaultText: "Vector DB", size: Size2D(width: 146, height: 88), strokeColor: .purple, fillColor: .fillPurple, tags: ["vector", "rag"]),
        ShapeTemplate(id: "tpl-decision", name: "条件判断", category: "AI & 工作流", iconName: "questionmark.diamond", kind: .diamond, defaultText: "Condition?", size: Size2D(width: 150, height: 96), strokeColor: .amber, fillColor: .fillYellow, tags: ["decision"]),
        ShapeTemplate(id: "tpl-sticky", name: "便签批注", category: "标注与分组", iconName: "note.text", kind: .stickyNote, defaultText: "TODO / 备注...", size: Size2D(width: 184, height: 120), strokeColor: .amber, fillColor: .fillYellow, tags: ["note"]),
        ShapeTemplate(id: "tpl-zone", name: "层级分组框", category: "标注与分组", iconName: "rectangle.dashed", kind: .frame, defaultText: "Service Cluster", size: Size2D(width: 340, height: 220), strokeColor: .slate, fillColor: .fillSlate, tags: ["zone", "group"]),
        ShapeTemplate(id: "tpl-mindmap", name: "思维导图", category: "标注与分组", iconName: "point.3.connected.trianglepath.dotted", kind: .mindMapNode, defaultText: "核心主题", size: Size2D(width: 172, height: 56), strokeColor: .indigo, fillColor: .fillBlue, tags: ["mindmap"]),
        ShapeTemplate(id: "tpl-table", name: "数据表格", category: "标注与分组", iconName: "tablecells", kind: .table, defaultText: "", size: Size2D(width: 440, height: 196), strokeColor: .ink, fillColor: .fillBlue, tags: ["table"]),
    ]
}
