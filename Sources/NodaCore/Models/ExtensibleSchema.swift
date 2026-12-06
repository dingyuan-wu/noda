import CryptoKit
import Foundation

/// Recursive, strongly-typed, `Sendable` JSON value for future-proof plugin/AI/MCP metadata extensions.
public enum JSONValue: Codable, Hashable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let b = try? container.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? container.decode(Int.self) {
            self = .int(i)
        } else if let d = try? container.decode(Double.self) {
            self = .double(d)
        } else if let s = try? container.decode(String.self) {
            self = .string(s)
        } else if let arr = try? container.decode([JSONValue].self) {
            self = .array(arr)
        } else if let obj = try? container.decode([String: JSONValue].self) {
            self = .object(obj)
        } else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unsupported JSONValue")
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let s): try container.encode(s)
        case .int(let i): try container.encode(i)
        case .double(let d): try container.encode(d)
        case .bool(let b): try container.encode(b)
        case .array(let a): try container.encode(a)
        case .object(let o): try container.encode(o)
        case .null: try container.encodeNil()
        }
    }

    public var stringValue: String? {
        if case .string(let s) = self { return s }
        return nil
    }
}

/// High-level semantic classification so AI agents, search, and future linters understand board intent.
public enum SemanticRole: String, Codable, CaseIterable, Sendable, Identifiable {
    case client
    case gateway
    case service
    case database
    case cache
    case queue
    case aiAgent
    case decision
    case external
    case group
    case topic
    case dataTable
    case note
    case custom

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .client: return "客户端"
        case .gateway: return "网关 / 入口"
        case .service: return "业务服务"
        case .database: return "数据库"
        case .cache: return "缓存"
        case .queue: return "消息队列"
        case .aiAgent: return "AI / Agent"
        case .decision: return "决策分支"
        case .external: return "外部系统"
        case .group: return "分层分组"
        case .topic: return "导图主题"
        case .dataTable: return "数据表格"
        case .note: return "批注便签"
        case .custom: return "自定义"
        }
    }

    public var defaultIcon: String {
        switch self {
        case .client: return "laptopcomputer"
        case .gateway: return "network"
        case .service: return "cube.transparent"
        case .database: return "cylinder"
        case .cache: return "bolt.fill"
        case .queue: return "tray.2.fill"
        case .aiAgent: return "sparkles"
        case .decision: return "questionmark.diamond"
        case .external: return "cloud"
        case .group: return "rectangle.dashed"
        case .topic: return "point.3.connected.trianglepath.dotted"
        case .dataTable: return "tablecells"
        case .note: return "note.text"
        case .custom: return "square"
        }
    }
}

/// Content-addressed deduplicated binary asset (images, future SVG/PDF embeds),
/// stored once per document instead of duplicated across elements & undo snapshots.
public struct BoardAsset: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var mimeType: String
    public var sha256: String
    public var byteCount: Int
    public var pixelWidth: Int?
    public var pixelHeight: Int?
    public var data: Data
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        mimeType: String = "image/png",
        pixelWidth: Int? = nil,
        pixelHeight: Int? = nil,
        data: Data,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.mimeType = mimeType
        let digest = SHA256.hash(data: data)
        self.sha256 = digest.map { String(format: "%02x", $0) }.joined()
        self.byteCount = data.count
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.data = data
        self.createdAt = createdAt
    }
}
