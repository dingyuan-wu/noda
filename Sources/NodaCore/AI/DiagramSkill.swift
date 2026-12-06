import Foundation

public enum SkillCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case architecture
    case aiAgent
    case product
    case database
    case brainstorm
    case engineering
    case custom

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .architecture: return "系统架构"
        case .aiAgent: return "AI & Agent"
        case .product: return "产品流程"
        case .database: return "数据建模"
        case .brainstorm: return "思维导图"
        case .engineering: return "工程排障"
        case .custom: return "自定义"
        }
    }
}

public struct DiagramSkill: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var icon: String
    public var category: SkillCategory
    public var summary: String
    public var instructions: String
    public var promptTemplate: String
    public var preferredStyle: RenderStyle?
    public var isBuiltIn: Bool
    public var sourcePath: String?

    public init(
        id: String = UUID().uuidString,
        name: String,
        icon: String = "sparkles",
        category: SkillCategory = .custom,
        summary: String = "",
        instructions: String,
        promptTemplate: String = "",
        preferredStyle: RenderStyle? = nil,
        isBuiltIn: Bool = false,
        sourcePath: String? = nil
    ) {
        self.id = id
        self.name = name
        self.icon = icon
        self.category = category
        self.summary = summary
        self.instructions = instructions
        self.promptTemplate = promptTemplate
        self.preferredStyle = preferredStyle
        self.isBuiltIn = isBuiltIn
        self.sourcePath = sourcePath
    }

    /// Serializes a skill into clean `SKILL.md` Markdown with YAML frontmatter.
    public func toMarkdown() -> String {
        let styleLine = preferredStyle.map { "preferred_style: \($0.rawValue)\n" } ?? ""
        let templateBlock = promptTemplate.isEmpty ? "" : "\n## Prompt Template\n\(promptTemplate)\n"
        return """
        ---
        id: \(id)
        name: \(name)
        icon: \(icon)
        category: \(category.rawValue)
        description: \(summary.replacingOccurrences(of: "\n", with: " "))
        \(styleLine)---

        \(instructions.trimmingCharacters(in: .whitespacesAndNewlines))
        \(templateBlock)
        """
    }

    /// Parses a `SKILL.md` or custom `.md` file with optional YAML frontmatter.
    public static func fromMarkdown(_ content: String, fileURL: URL) -> DiagramSkill {
        var meta: [String: String] = [:]
        var body = content

        if content.hasPrefix("---") {
            let parts = content.components(separatedBy: "\n---")
            if parts.count >= 2 {
                let header = parts[0].dropFirst(3)
                for line in header.components(separatedBy: .newlines) {
                    guard let colon = line.firstIndex(of: ":") else { continue }
                    let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                    let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: CharacterSet(charactersIn: "\"' "))
                    if !k.isEmpty { meta[k] = v }
                }
                body = parts.dropFirst().joined(separator: "\n---").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        var instructions = body
        var promptTemplate = ""
        if let range = body.range(of: "## Prompt Template") {
            instructions = String(body[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            promptTemplate = String(body[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let fallbackName = fileURL.lastPathComponent.lowercased() == "skill.md"
            ? fileURL.deletingLastPathComponent().lastPathComponent
            : fileURL.deletingPathExtension().lastPathComponent

        let style = meta["preferred_style"].flatMap { RenderStyle(rawValue: $0) }
        let category = meta["category"].flatMap { SkillCategory(rawValue: $0) } ?? .custom

        return DiagramSkill(
            id: meta["id"] ?? "disk-\(fallbackName.lowercased())",
            name: meta["name"] ?? fallbackName,
            icon: meta["icon"] ?? "wand.and.stars",
            category: category,
            summary: meta["description"] ?? "从本地 Markdown Skill 加载",
            instructions: instructions.isEmpty ? content : instructions,
            promptTemplate: promptTemplate,
            preferredStyle: style,
            isBuiltIn: false,
            sourcePath: fileURL.path
        )
    }

    public static let builtInSkills: [DiagramSkill] = [
        DiagramSkill(
            id: "builtin-cloud-arch",
            name: "云原生架构师",
            icon: "server.rack",
            category: .architecture,
            summary: "按接入层、业务服务层、数据存储层分层分组，生成高可用系统架构图",
            instructions: """
            Use `flowchart LR` or `flowchart TD` with clear `subgraph` layers:
            - 接入层 (Client / CDN / API Gateway)
            - 核心服务层 (Microservices / Worker / Scheduler)
            - 数据与中间件层 ([(Database)], [(Redis Cache)], [(Message Queue)])
            Label key protocols on arrows such as `HTTPS`, `gRPC`, `Async Event`, `Read/Write`.
            Keep 8–13 clean nodes with zero orphan nodes.
            """,
            promptTemplate: "设计一个高并发微服务系统架构图，包含客户端、网关、认证、订单/支付核心服务、Redis缓存、Kafka消息队列与PostgreSQL主从库",
            preferredStyle: .architectural,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-ai-agent",
            name: "AI Agent & RAG 蓝图",
            icon: "brain.head.profile",
            category: .aiAgent,
            summary: "擅长绘制 LLM Agent 编排、工具调用循环、RAG 检索重排与记忆存储",
            instructions: """
            Design an AI system diagram with explicit distinction between:
            - Offline Indexing Pipeline vs Online Query/Agent Loop (use `subgraph`)
            - Decision diamonds `{Need Tool?}` or `{Relevance OK?}` for agentic reflection loops
            - Databases `[(Vector DB)]`, `[(Memory Store)]` for persistence
            - Dashed arrows `-.->` for feedback/evaluation/observability loops.
            """,
            promptTemplate: "画一个具备多工具调用、混合检索(BM25+向量)、重排判断、长期记忆和输出护栏的本地 AI Agent 架构图",
            preferredStyle: .architectural,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-product-flow",
            name: "产品流程 & 用户旅程",
            icon: "point.3.connected.trianglepath.dotted",
            category: .product,
            summary: "手绘亲和力风格，突出用户触点、关键决策分支、异常兜底与转化闭环",
            instructions: """
            Use `flowchart TD` focused on user experience and business state transitions.
            - Start and End with circles `((Start))` / `((Done))`.
            - Use rounded nodes `(Action)` for user-facing screens/actions.
            - Use diamonds `{Condition?}` for explicit Yes/No branches and error recovery paths.
            - Label every branch clearly (`通过` / `失败重试` / `跳过`).
            """,
            promptTemplate: "画一个 SaaS 产品新用户注册引导流程：落地页 -> 邮箱/Apple登录 -> 是否完成团队配置 -> 模板选择 -> 进入工作台，包含异常回退路径",
            preferredStyle: .sketchy,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-data-modeling",
            name: "数据库 ER & 领域建模",
            icon: "cylinder.split.1x2",
            category: .database,
            summary: "清晰表达核心实体、聚合根、一对多/多对多关系与事件流",
            instructions: """
            Model domain entities and storage tables cleanly:
            - Represent core tables/aggregates with `[(Entity Name)]` or `[Entity<br/>key fields]`.
            - Label arrows with cardinalities like `1:N`, `N:M`, `1:1`, `FK` or domain events.
            - Group bounded contexts into `subgraph` blocks.
            """,
            promptTemplate: "画一个协同白板应用的领域数据模型：Workspace、Board、Page、Element、ConnectorBinding、Snapshot 和 Skill",
            preferredStyle: .architectural,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-mindmap",
            name: "思维导图 & 脑暴发散",
            icon: "sparkles.rectangle.stack",
            category: .brainstorm,
            summary: "生成原生交互式多级思维导图（支持 Tab 扩写子节点、折叠分支与平衡排版）",
            instructions: """
            Output a native Mermaid `mindmap` inside a ```mermaid block (NOT flowchart):
            ```mermaid
            mindmap
              root((核心主题))
                分支一
                  要点 1
                  要点 2
                分支二
                  要点 3
                  要点 4
            ```
            - Use 2-space indentation strictly for hierarchy (3–5 main branches, 2–4 leaves each).
            - Keep every node concise (2–8 words) in the user's language.
            """,
            promptTemplate: "围绕「如何打造一个 GitHub 万星的 macOS 原生开源效率工具」生成结构清晰的思维导图，包含产品定位、极致体验、AI 杀手锏、开源传播四个分支",
            preferredStyle: .sketchy,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-apple-swift",
            name: "Apple / Swift 原生架构",
            icon: "apple.logo",
            category: .engineering,
            summary: "专为 SwiftUI、AppKit、Observation、CoreGraphics/Metal 与 FoundationModels 分层设计",
            instructions: """
            Structure the diagram around clean Apple-platform engineering layers using `subgraph`:
            - Presentation Layer (SwiftUI Liquid Glass + AppKit Bridge)
            - State & Domain Layer (@Observable Store + Undo/Redo)
            - Rendering & Core Engine (CoreGraphics / Metal / Geometry)
            - Local Storage & AI Layer (JSON / Spotlight / FoundationModels / Cloud API)
            """,
            promptTemplate: "画一个纯 Swift macOS 26 原生桌面应用的分层架构图，涵盖 Liquid Glass UI、AppKit 画布、NodaCore 引擎、本地存储和双引擎 AI 层",
            preferredStyle: .architectural,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-incident-rca",
            name: "故障排障 & 根因分析",
            icon: "stethoscope",
            category: .engineering,
            summary: "梳理告警触发、排查分支、根因定位、止损方案与复盘改进项",
            instructions: """
            Use `flowchart TD` to map an incident triage or root-cause analysis tree:
            - Alert trigger `((Alert))` -> Diagnostics -> Decision diamonds `{Metric Spike?}` -> Root cause -> Immediate Mitigation + Long-term Fix.
            """,
            promptTemplate: "画一个接口 P99 延迟飙升的线上故障排查决策树，包含网关限流、慢查询、Redis 击穿、GC 抖动四个排查方向和对应止损动作",
            preferredStyle: .sketchy,
            isBuiltIn: true
        ),
        DiagramSkill(
            id: "builtin-canvas-refactor",
            name: "画布整理 & 架构美化师",
            icon: "wand.and.stars",
            category: .architecture,
            summary: "读取当前画布内容，统一命名、补全缺失连线标签、按层级自动分组",
            instructions: """
            Refactor and polish the existing diagram:
            - Preserve all meaningful nodes and semantics.
            - Standardize concise, parallel naming.
            - Group related nodes into clean `subgraph` layers.
            - Add clear action/protocol labels on edges and remove redundant crossing links.
            """,
            promptTemplate: "优化整理当前画布：统一命名风格、合理分层分组，并补全关键连线说明",
            preferredStyle: .architectural,
            isBuiltIn: true
        ),
    ]
}
