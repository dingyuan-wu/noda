import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public enum AIProviderKind: String, Codable, CaseIterable, Sendable, Identifiable {
    case deepseekFlash
    case appleIntelligence
    case customOpenAI

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .deepseekFlash: return "DeepSeek Flash"
        case .appleIntelligence: return "Apple Intelligence (端侧)"
        case .customOpenAI: return "OpenAI-Compatible"
        }
    }
}

public struct AIGenerationRecord: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var timestamp: Date
    public var prompt: String
    public var skillNames: [String]
    public var provider: String
    public var mermaidCode: String

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        prompt: String,
        skillNames: [String] = [],
        provider: String,
        mermaidCode: String
    ) {
        self.id = id
        self.timestamp = timestamp
        self.prompt = prompt
        self.skillNames = skillNames
        self.provider = provider
        self.mermaidCode = mermaidCode
    }
}

public struct AISettings: Codable, Hashable, Sendable {
    public static let defaultSystemPrompt = """
    You are an expert software architect and visual diagram designer.
    Convert the user's request into clean, valid Mermaid flowchart syntax.
    Rules:
    1. Output ONLY a single ```mermaid fenced code block, no explanations before or after.
    2. Start with `flowchart TD` or `flowchart LR`.
    3. Use concise node labels (2-6 words). Match the user's language (Chinese if user writes Chinese).
    4. Use expressive node shapes appropriately:
       - [Box] for services/steps
       - (Rounded) for clients/UI
       - {Decision} for branches/conditions
       - [(Database)] for storage/cache/queues
       - ((Circle)) for start/end/events
    5. Use `subgraph` blocks when grouping logical layers.
    6. Keep diagrams readable with 5 to 14 nodes and meaningful edge labels.
    """

    public var provider: AIProviderKind
    public var deepseekBaseURL: String
    public var deepseekModel: String
    public var customBaseURL: String
    public var customModel: String
    public var customAPIKey: String
    public var customSystemPrompt: String
    public var temperature: Double

    public static let `default` = AISettings()

    public init(
        provider: AIProviderKind = .deepseekFlash,
        deepseekBaseURL: String = "https://api.deepseek.com/chat/completions",
        deepseekModel: String = "deepseek-flash",
        customBaseURL: String = "https://api.openai.com/v1/chat/completions",
        customModel: String = "gpt-4o-mini",
        customAPIKey: String = "",
        customSystemPrompt: String = AISettings.defaultSystemPrompt,
        temperature: Double = 0.3
    ) {
        self.provider = provider
        self.deepseekBaseURL = deepseekBaseURL
        self.deepseekModel = deepseekModel
        self.customBaseURL = customBaseURL
        self.customModel = customModel
        self.customAPIKey = customAPIKey
        self.customSystemPrompt = customSystemPrompt
        self.temperature = temperature
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        provider = try c.decodeIfPresent(AIProviderKind.self, forKey: .provider) ?? .deepseekFlash
        deepseekBaseURL = try c.decodeIfPresent(String.self, forKey: .deepseekBaseURL) ?? "https://api.deepseek.com/chat/completions"
        deepseekModel = try c.decodeIfPresent(String.self, forKey: .deepseekModel) ?? "deepseek-flash"
        customBaseURL = try c.decodeIfPresent(String.self, forKey: .customBaseURL) ?? "https://api.openai.com/v1/chat/completions"
        customModel = try c.decodeIfPresent(String.self, forKey: .customModel) ?? "gpt-4o-mini"
        customAPIKey = try c.decodeIfPresent(String.self, forKey: .customAPIKey) ?? ""
        customSystemPrompt = try c.decodeIfPresent(String.self, forKey: .customSystemPrompt) ?? AISettings.defaultSystemPrompt
        temperature = try c.decodeIfPresent(Double.self, forKey: .temperature) ?? 0.3
    }
}

public enum AIDiagramError: LocalizedError, Sendable {
    case missingAPIKey(String)
    case appleIntelligenceUnavailable(String)
    case networkFailure(String)
    case invalidResponse(String)

    public var errorDescription: String? {
        switch self {
        case .missingAPIKey(let msg): return msg
        case .appleIntelligenceUnavailable(let msg): return msg
        case .networkFailure(let msg): return msg
        case .invalidResponse(let msg): return msg
        }
    }
}

public struct AIDiagramResult: Sendable {
    public var mermaidCode: String
    public var rawText: String
    public var providerUsed: String

    public init(mermaidCode: String, rawText: String = "", providerUsed: String) {
        self.mermaidCode = mermaidCode
        self.rawText = rawText
        self.providerUsed = providerUsed
    }
}

public enum AIDiagramService {
    public static func hasDeepSeekKey(dotEnvURL: URL? = nil) -> Bool {
        resolvedDeepSeekAPIKey(override: nil, dotEnvURL: dotEnvURL) != nil
    }

    public static func resolvedDeepSeekAPIKey(override: String? = nil, dotEnvURL: URL? = nil) -> String? {
        if let override, !override.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return override.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return EnvConfigLoader.resolvedValue(
            forKeys: ["DEEPSEEK_API", "DEEPSEEK_API_KEY"],
            dotEnvURL: dotEnvURL
        )
    }

    public static var isAppleIntelligenceAvailable: Bool {
        #if canImport(FoundationModels)
        if case .available = SystemLanguageModel.default.availability {
            return true
        }
        return false
        #else
        return false
        #endif
    }

    public static func composeSystemPrompt(base: String, activeSkills: [DiagramSkill]) -> String {
        let trimmedBase = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBase = trimmedBase.isEmpty ? AISettings.defaultSystemPrompt : trimmedBase
        guard !activeSkills.isEmpty else { return effectiveBase }

        var parts = [effectiveBase, "\nActive Diagram Skills (follow these specialized guidelines closely):"]
        for skill in activeSkills {
            parts.append("### Skill: \(skill.name)\n\(skill.instructions.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        return parts.joined(separator: "\n\n")
    }

    public static func generateMermaid(
        prompt: String,
        existingMermaid: String? = nil,
        activeSkills: [DiagramSkill] = [],
        settings: AISettings = .default
    ) async throws -> AIDiagramResult {
        var fullPrompt = prompt
        if let existing = existingMermaid, !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            fullPrompt = """
            Current board diagram (Mermaid):
            ```mermaid
            \(existing)
            ```

            User instruction:
            \(prompt)

            Return the updated complete Mermaid flowchart inside a single ```mermaid block.
            """
        }

        let systemPrompt = composeSystemPrompt(base: settings.customSystemPrompt, activeSkills: activeSkills)
        let (raw, providerName) = try await complete(
            systemPrompt: systemPrompt,
            userPrompt: fullPrompt,
            settings: settings
        )
        return AIDiagramResult(
            mermaidCode: MermaidEngine.extractMermaidBlock(from: raw),
            rawText: raw,
            providerUsed: providerName
        )
    }

    public static func generateSurgicalPatch(
        instruction: String,
        document: BoardDocument,
        activeSkills: [DiagramSkill] = [],
        settings: AISettings = .default
    ) async throws -> (batch: CanvasPatchBatch, refMap: [String: UUID], provider: String) {
        let built = CanvasAIProtocol.buildSnapshot(for: document)
        let skillAddendum = activeSkills.isEmpty
            ? ""
            : "\nActive Skills Guidance:\n" + activeSkills.map { "- \($0.name): \($0.instructions)" }.joined(separator: "\n")

        let sys = """
        You are Noda's surgical canvas agent. You receive the current whiteboard as a compact JSON graph (`nodes`, `edges`) where every item has a short `ref` (like `n1`, `t1`, `m1`, `e1`).
        Apply the user's requested edits WITHOUT destroying unrelated existing elements.
        Output ONLY a single valid JSON object matching this schema (no markdown explanation outside ```json):
        {
          "summary": "简短中文总结本次改动",
          "operations": [
            { "op": "createNode", "ref": "new1", "kind": "roundedRectangle|rectangle|diamond|database|ellipse|stickyNote", "text": "Label", "role": "service|database|cache|gateway|queue|client|aiAgent|decision|note", "near": "n1", "placement": "right|left|above|below", "stroke": "indigo|blue|teal|green|amber|orange|red|purple|ink", "fill": "fillBlue|fillGreen|fillYellow|fillOrange|fillRed|fillPurple|fillTeal|fillWhite", "notes": "可选详细说明" },
            { "op": "updateNode", "target": "n1", "text": "...", "stroke": "...", "fill": "...", "notes": "...", "role": "..." },
            { "op": "deleteNode", "target": "n2" },
            { "op": "connect", "from": "n1", "to": "new1", "label": "gRPC", "routing": "curved|orthogonal|straight", "dashed": false },
            { "op": "createMindMap", "ref": "mm1", "text": "核心主题", "children": ["分支1", "分支2"], "layout": "balanced|rightTree|downTree" },
            { "op": "addMindMapChildren", "parent": "m1", "children": ["新子节点1", "新子节点2"] },
            { "op": "createTable", "ref": "tbl1", "rows": [["列1","列2"],["值1","值2"]] },
            { "op": "updateTableCell", "target": "t1", "row": 1, "col": 2, "value": "已完成" },
            { "op": "groupInFrame", "targets": ["n1", "new1"], "text": "Core Layer" },
            { "op": "setBoardStyle", "theme": "paper|pureWhite|sage|mist|blueprint|midnight", "background": "dots|grid|isometric|lined|plain", "renderStyle": "sketchy|architectural" }
          ]
        }
        Rules:
        - Prefer `near` + `placement` when adding nodes next to existing ones so layout stays clean.
        - Use existing `ref` IDs from the snapshot to update, connect, or delete existing elements.
        - Match the user's language (Chinese if user writes Chinese).
        \(skillAddendum)
        """

        let userPrompt = """
        Current board semantic snapshot:
        ```json
        \(built.snapshot.toPrettyJSON())
        ```

        User edit instruction:
        \(instruction)
        """

        let (raw, provider) = try await complete(systemPrompt: sys, userPrompt: userPrompt, settings: settings)
        let batch = try CanvasAIProtocol.decodePatchBatch(from: raw)
        return (batch, built.refToUUID, provider)
    }

    public static func generateTable(
        prompt: String,
        settings: AISettings = .default
    ) async throws -> TableData {
        let sys = """
        You are a concise data & product architect.
        Output ONLY a clean GitHub-Flavored Markdown pipe table (4–6 rows, 3–5 columns) answering the user's request.
        Match the user's language (Chinese if user writes Chinese). Keep each cell concise (under 18 characters).
        No prose or code fences before or after the table.
        """
        let (raw, _) = try await complete(systemPrompt: sys, userPrompt: prompt, settings: settings)
        guard let table = TableData.fromMarkdown(raw) else {
            throw AIDiagramError.invalidResponse("未能解析出有效表格，请重试或换个描述。")
        }
        return table
    }

    public static func explainDiagram(
        mermaid: String,
        settings: AISettings = .default
    ) async throws -> String {
        let sys = """
        You are a concise staff architect. Summarize the given Mermaid diagram in Chinese using 3–5 crisp bullet points (max 140 Chinese characters total), suitable to place on a whiteboard sticky note. No markdown code fences.
        """
        let (raw, _) = try await complete(systemPrompt: sys, userPrompt: mermaid, settings: settings)
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func expandNode(
        nodeLabel: String,
        contextMermaid: String?,
        activeSkills: [DiagramSkill] = [],
        settings: AISettings = .default
    ) async throws -> AIDiagramResult {
        let prompt = """
        Expand the component "\(nodeLabel)" into a detailed internal sub-architecture or workflow with 4–7 concrete sub-components and clear data flow arrows.
        """
        return try await generateMermaid(
            prompt: prompt,
            existingMermaid: contextMermaid,
            activeSkills: activeSkills,
            settings: settings
        )
    }

    private static func complete(
        systemPrompt: String,
        userPrompt: String,
        settings: AISettings
    ) async throws -> (String, String) {
        switch settings.provider {
        case .deepseekFlash:
            guard let apiKey = resolvedDeepSeekAPIKey(override: settings.customAPIKey.isEmpty ? nil : settings.customAPIKey) else {
                throw AIDiagramError.missingAPIKey("未找到 DeepSeek API Key，请检查 ~/.env 中的 DEEPSEEK_API 或在设置中填入。")
            }
            let raw = try await callChatCompletions(
                endpoint: settings.deepseekBaseURL,
                apiKey: apiKey,
                model: settings.deepseekModel,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                temperature: settings.temperature
            )
            return (raw, "DeepSeek (\(settings.deepseekModel))")

        case .appleIntelligence:
            let raw = try await callAppleFoundationModels(
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
            return (raw, "Apple Intelligence")

        case .customOpenAI:
            let key = settings.customAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedEndpoint = normalizedChatCompletionsEndpoint(settings.customBaseURL)
            let isLocal = isLocalEndpoint(normalizedEndpoint)
            guard !key.isEmpty || isLocal else {
                throw AIDiagramError.missingAPIKey("请在设置中填入自定义 API Key。")
            }
            let raw = try await callChatCompletions(
                endpoint: normalizedEndpoint,
                apiKey: key,
                model: settings.customModel,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt,
                temperature: settings.temperature
            )
            return (raw, settings.customModel)
        }
    }

    /// Normalizes common OpenAI-compatible base URLs (e.g. `https://host/v1` -> `https://host/v1/chat/completions`).
    public static func normalizedChatCompletionsEndpoint(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let noTrailing = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        if noTrailing.lowercased().hasSuffix("/chat/completions") {
            return noTrailing
        }
        if noTrailing.lowercased().hasSuffix("/v1") || noTrailing.lowercased().hasSuffix("/openai") {
            return noTrailing + "/chat/completions"
        }
        return noTrailing
    }

    public static func isLocalEndpoint(_ endpoint: String) -> Bool {
        guard let host = URL(string: endpoint)?.host?.lowercased() else { return false }
        return host == "localhost" || host == "127.0.0.1" || host == "::1"
    }

    /// Tests the active AI provider configuration and returns a concise Chinese status message with latency.
    public static func testConnection(settings: AISettings) async -> Result<String, Error> {
        let start = Date()
        switch settings.provider {
        case .appleIntelligence:
            if isAppleIntelligenceAvailable {
                return .success("Apple Intelligence 端侧模型已就绪（本地离线可用）")
            } else {
                return .failure(AIDiagramError.appleIntelligenceUnavailable("当前设备未启用或不支持 Apple Intelligence，请切换 DeepSeek 或自定义接口。"))
            }

        case .deepseekFlash:
            guard let apiKey = resolvedDeepSeekAPIKey(override: settings.customAPIKey.isEmpty ? nil : settings.customAPIKey) else {
                return .failure(AIDiagramError.missingAPIKey("未检测到 DEEPSEEK_API，请检查 ~/.env 或填入覆盖 Key。"))
            }
            do {
                let endpoint = normalizedChatCompletionsEndpoint(settings.deepseekBaseURL)
                _ = try await callChatCompletions(
                    endpoint: endpoint,
                    apiKey: apiKey,
                    model: settings.deepseekModel,
                    systemPrompt: "Reply briefly with OK.",
                    userPrompt: "OK",
                    temperature: 0.0,
                    timeout: 15
                )
                let ms = Int(Date().timeIntervalSince(start) * 1000)
                return .success("连接成功 · DeepSeek (\(settings.deepseekModel)) · \(ms)ms")
            } catch {
                return .failure(error)
            }

        case .customOpenAI:
            let endpoint = normalizedChatCompletionsEndpoint(settings.customBaseURL)
            let key = settings.customAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !key.isEmpty || isLocalEndpoint(endpoint) else {
                return .failure(AIDiagramError.missingAPIKey("请先填入 API Key（本地 localhost / Ollama 可留空）。"))
            }
            do {
                _ = try await callChatCompletions(
                    endpoint: endpoint,
                    apiKey: key,
                    model: settings.customModel,
                    systemPrompt: "Reply briefly with OK.",
                    userPrompt: "OK",
                    temperature: 0.0,
                    timeout: 15
                )
                let ms = Int(Date().timeIntervalSince(start) * 1000)
                return .success("连接成功 · \(settings.customModel) · \(ms)ms")
            } catch {
                return .failure(error)
            }
        }
    }

    private static func callAppleFoundationModels(systemPrompt: String, userPrompt: String) async throws -> String {
        #if canImport(FoundationModels)
        switch SystemLanguageModel.default.availability {
        case .available:
            let session = LanguageModelSession(model: .default, instructions: systemPrompt)
            let response = try await session.respond(to: Prompt(userPrompt))
            return response.content
        case .unavailable(let reason):
            throw AIDiagramError.appleIntelligenceUnavailable("Apple Intelligence 不可用：\(reason)。请切换到 DeepSeek Flash。")
        }
        #else
        throw AIDiagramError.appleIntelligenceUnavailable("当前环境不支持 FoundationModels。")
        #endif
    }

    private static func callChatCompletions(
        endpoint: String,
        apiKey: String,
        model: String,
        systemPrompt: String,
        userPrompt: String,
        temperature: Double,
        timeout: TimeInterval = 60
    ) async throws -> String {
        let normalized = normalizedChatCompletionsEndpoint(endpoint)
        guard let url = URL(string: normalized) else {
            throw AIDiagramError.networkFailure("无效的 API Endpoint: \(endpoint)")
        }

        struct ChatMessage: Encodable {
            let role: String
            let content: String
        }
        struct ChatRequest: Encodable {
            let model: String
            let messages: [ChatMessage]
            let temperature: Double
        }
        struct ChatResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String?
                    let reasoning_content: String?
                }
                let message: Message
            }
            struct APIError: Decodable {
                let message: String
            }
            let choices: [Choice]?
            let error: APIError?
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let payload = ChatRequest(
            model: model,
            messages: [
                ChatMessage(role: "system", content: systemPrompt),
                ChatMessage(role: "user", content: userPrompt),
            ],
            temperature: temperature
        )
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIDiagramError.networkFailure("未收到有效 HTTP 响应")
        }

        let decoded = try? JSONDecoder().decode(ChatResponse.self, from: data)
        if !(200...299).contains(http.statusCode) {
            let msg = decoded?.error?.message ?? String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw AIDiagramError.networkFailure("API 请求失败 (\(http.statusCode)): \(msg)")
        }

        guard let content = decoded?.choices?.first?.message.content, !content.isEmpty else {
            throw AIDiagramError.invalidResponse("模型返回内容为空")
        }
        return content
    }

    public static let promptPresets: [(title: String, prompt: String)] = [
        ("微服务电商架构", "画一个高并发微服务电商系统架构图，包含客户端、API网关、订单服务、支付服务、Redis缓存、Kafka消息队列和PostgreSQL数据库，按层级用subgraph分组"),
        ("RAG AI Agent 流程", "画一个本地知识库 RAG Agent 工作流程图，包含文档切片、向量化入库、用户提问、语义检索、重排判断、LLM生成回答与引用溯源"),
        ("用户登录鉴权流", "画一个包含 OAuth2、JWT、Refresh Token 和风控校验的用户登录流程图"),
        ("macOS 本地应用架构", "画一个 Swift 原生 macOS 应用架构图：SwiftUI Liquid Glass UI 层、Canvas 渲染引擎、本地 JSON/Spotlight 存储层、AI 模型层"),
    ]
}
