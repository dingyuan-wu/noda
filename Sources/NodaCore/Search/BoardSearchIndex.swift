import CoreFoundation
import Foundation

public enum SearchResultCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case all
    case node
    case mindMap
    case table
    case note

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .all: return "全部"
        case .node: return "图形"
        case .mindMap: return "导图"
        case .table: return "表格"
        case .note: return "备注"
        }
    }

    public var systemImage: String {
        switch self {
        case .all: return "magnifyingglass"
        case .node: return "square.on.circle"
        case .mindMap: return "point.3.connected.trianglepath.dotted"
        case .table: return "tablecells"
        case .note: return "doc.text"
        }
    }
}

public struct SearchHit: Identifiable, Hashable, Sendable {
    public var id: String {
        "\(boardURL.path)::\(pageID?.uuidString ?? "p")::\(elementID?.uuidString ?? "board")::\(badge)"
    }
    public var score: Int
    public var boardTitle: String
    public var boardURL: URL
    public var folderPath: String
    public var pageID: UUID?
    public var pageName: String?
    public var elementID: UUID?
    public var elementKind: ElementKind?
    public var category: SearchResultCategory
    public var badge: String
    public var snippet: String
    public var matchedTerms: [String]
}

public enum PinyinHelper {
    /// Converts Chinese (or mixed) text into `(fullPinyin, initials)` using Apple's native CoreFoundation transform.
    /// Example: `"思维导图"` -> `("siweidaotu", "swdt")`.
    public static func pinyinForms(for text: String) -> (full: String, initials: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ("", "") }

        // Fast path: pure ASCII needs no CFStringTransform
        if trimmed.unicodeScalars.allSatisfy({ $0.isASCII }) {
            let lower = trimmed.lowercased()
            let initials = lower
                .split { !$0.isLetter && !$0.isNumber }
                .compactMap(\.first)
                .map(String.init)
                .joined()
            return (lower.replacingOccurrences(of: " ", with: ""), initials)
        }

        let mutable = NSMutableString(string: trimmed)
        CFStringTransform(mutable, nil, kCFStringTransformToLatin, false)
        CFStringTransform(mutable, nil, kCFStringTransformStripDiacritics, false)
        let latin = (mutable as String).lowercased()

        let syllables = latin.split { !$0.isLetter && !$0.isNumber }
        let full = syllables.joined()
        let initials = syllables.compactMap(\.first).map(String.init).joined()
        return (full, initials)
    }
}

/// Lightweight, asset-free in-memory search index supporting:
/// - Incremental single-board upsert/remove (zero repeated disk JSON decoding on keystrokes!)
/// - Multi-word AND search, `#tag` & `@role` structured filters
/// - Chinese full Pinyin & Pinyin initials matching (`jiagou` / `jg` -> `架构`)
/// - Relevance ranking (Board Title > Exact Node > Table Cell > Notes/Tags > Pinyin)
public struct BoardSearchIndex: Sendable {
    public struct Entry: Sendable {
        public let boardID: UUID
        public let boardTitle: String
        public let boardURL: URL
        public let folderPath: String
        public let updatedAt: Date
        public let pageID: UUID?
        public let pageName: String?
        public let elementID: UUID?
        public let elementKind: ElementKind?
        public let category: SearchResultCategory
        public let badge: String
        public let primaryText: String
        public let notesText: String
        public let tableCells: [String]
        public let tags: [String]
        public let roleName: String
        public let roleRaw: String
        public let searchLower: String
        public let pinyinFull: String
        public let pinyinInitials: String
    }

    private var entriesByBoardPath: [String: [Entry]] = [:]

    public init() {}

    public var indexedBoardCount: Int { entriesByBoardPath.count }
    public var indexedEntryCount: Int { entriesByBoardPath.values.reduce(0) { $0 + $1.count } }

    public mutating func clear() {
        entriesByBoardPath.removeAll()
    }

    public mutating func remove(boardURL: URL) {
        entriesByBoardPath.removeValue(forKey: boardURL.standardizedFileURL.path)
    }

    /// Incrementally updates index entries for a single board document.
    public mutating func upsert(document: BoardDocument, url: URL, folderPath: String) {
        let key = url.standardizedFileURL.path
        var entries: [Entry] = []

        // 1. Board-level entry
        let boardPinyin = PinyinHelper.pinyinForms(for: "\(document.title) \(folderPath)")
        entries.append(
            Entry(
                boardID: document.id,
                boardTitle: document.title,
                boardURL: url,
                folderPath: folderPath,
                updatedAt: document.updatedAt,
                pageID: document.activePageID,
                pageName: nil,
                elementID: nil,
                elementKind: nil,
                category: .all,
                badge: "画板",
                primaryText: document.title,
                notesText: folderPath,
                tableCells: [],
                tags: [],
                roleName: "",
                roleRaw: "",
                searchLower: "\(document.title) \(folderPath)".lowercased(),
                pinyinFull: boardPinyin.full,
                pinyinInitials: boardPinyin.initials
            )
        )

        // 2. Element-level entries across all pages
        for page in document.pages {
            for el in page.elements {
                let cells = el.tableData?.rows.flatMap { $0 }.filter { !$0.isEmpty } ?? []
                let roleName = el.semanticRole?.chineseName ?? ""
                let roleRaw = el.semanticRole?.rawValue ?? ""

                let hasContent = !el.text.isEmpty || !el.notes.isEmpty || !cells.isEmpty || !el.tags.isEmpty || !roleName.isEmpty
                guard hasContent else { continue }

                let cat: SearchResultCategory
                let badge: String
                switch el.kind {
                case .mindMapNode:
                    cat = .mindMap; badge = "导图"
                case .table:
                    cat = .table; badge = "表格"
                case .stickyNote:
                    cat = .note; badge = "便签"
                default:
                    cat = !el.notes.isEmpty && el.text.isEmpty ? .note : .node
                    badge = el.kind.chineseName
                }

                let combined = [
                    el.text,
                    cells.joined(separator: " "),
                    el.notes,
                    el.tags.joined(separator: " "),
                    roleName,
                    roleRaw,
                    page.name,
                ].filter { !$0.isEmpty }.joined(separator: " ")

                let py = PinyinHelper.pinyinForms(for: combined)
                entries.append(
                    Entry(
                        boardID: document.id,
                        boardTitle: document.title,
                        boardURL: url,
                        folderPath: folderPath,
                        updatedAt: document.updatedAt,
                        pageID: page.id,
                        pageName: page.name,
                        elementID: el.id,
                        elementKind: el.kind,
                        category: cat,
                        badge: badge,
                        primaryText: el.text,
                        notesText: el.notes,
                        tableCells: cells,
                        tags: el.tags,
                        roleName: roleName,
                        roleRaw: roleRaw,
                        searchLower: combined.lowercased(),
                        pinyinFull: py.full,
                        pinyinInitials: py.initials
                    )
                )
            }
        }

        entriesByBoardPath[key] = entries
    }

    /// Rebuilds the entire index from disk (intended to run off the main thread).
    public static func build(from workspace: WorkspaceManager) -> BoardSearchIndex {
        var index = BoardSearchIndex()
        for summary in workspace.listBoards() {
            if let doc = try? workspace.load(from: summary.url) {
                index.upsert(document: doc, url: summary.url, folderPath: summary.folderPath)
            }
        }
        return index
    }

    // MARK: - Query & Relevance Ranking

    private struct ParsedQuery {
        var textTokens: [String]
        var requiredTags: [String]
        var requiredRoles: [String]

        var isEmpty: Bool {
            textTokens.isEmpty && requiredTags.isEmpty && requiredRoles.isEmpty
        }
    }

    private static func parseQuery(_ raw: String) -> ParsedQuery {
        let parts = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map { String($0).lowercased() }

        var tokens: [String] = []
        var tags: [String] = []
        var roles: [String] = []

        for part in parts {
            if part.hasPrefix("#"), part.count > 1 {
                tags.append(String(part.dropFirst()))
            } else if part.hasPrefix("@"), part.count > 1 {
                roles.append(String(part.dropFirst()))
            } else {
                tokens.append(part)
            }
        }
        return ParsedQuery(textTokens: tokens, requiredTags: tags, requiredRoles: roles)
    }

    public func search(
        query rawQuery: String,
        category: SearchResultCategory = .all,
        onlyBoardURL: URL? = nil,
        onlyPageID: UUID? = nil,
        limit: Int = 40
    ) -> [SearchHit] {
        let parsed = Self.parseQuery(rawQuery)
        guard !parsed.isEmpty else { return [] }

        let targetBoardPath = onlyBoardURL?.standardizedFileURL.path
        let candidateLists: [[Entry]]
        if let path = targetBoardPath {
            candidateLists = entriesByBoardPath[path].map { [$0] } ?? []
        } else {
            candidateLists = Array(entriesByBoardPath.values)
        }

        var hits: [SearchHit] = []

        for entries in candidateLists {
            for entry in entries {
                if let pageID = onlyPageID, entry.pageID != pageID { continue }
                if let _ = onlyBoardURL, entry.elementID == nil { continue }

                if category != .all {
                    if category == .note {
                        guard entry.category == .note || !entry.notesText.isEmpty else { continue }
                    } else if entry.category != category {
                        continue
                    }
                }

                // Check #tag filters
                if !parsed.requiredTags.isEmpty {
                    let lowerTags = entry.tags.map { $0.lowercased() }
                    let allTagsMatch = parsed.requiredTags.allSatisfy { req in
                        lowerTags.contains { $0.contains(req) }
                    }
                    if !allTagsMatch { continue }
                }

                // Check @role filters
                if !parsed.requiredRoles.isEmpty {
                    let roleHay = "\(entry.roleName) \(entry.roleRaw)".lowercased()
                    let rolePy = PinyinHelper.pinyinForms(for: entry.roleName)
                    let allRolesMatch = parsed.requiredRoles.allSatisfy { req in
                        roleHay.contains(req) || rolePy.full.contains(req) || rolePy.initials.contains(req)
                    }
                    if !allRolesMatch { continue }
                }

                // Check all text tokens (AND semantics) and accumulate relevance score
                var score = 0
                var matchedAll = true
                var matchedTerms: [String] = []
                var matchedViaNotesOnly = false

                let primaryLower = entry.primaryText.lowercased()
                let notesLower = entry.notesText.lowercased()

                for token in parsed.textTokens {
                    if primaryLower == token {
                        score += 120
                        matchedTerms.append(token)
                    } else if primaryLower.hasPrefix(token) {
                        score += 95
                        matchedTerms.append(token)
                    } else if primaryLower.contains(token) {
                        score += 80
                        matchedTerms.append(token)
                    } else if entry.tableCells.contains(where: { $0.lowercased().contains(token) }) {
                        score += 72
                        matchedTerms.append(token)
                    } else if notesLower.contains(token) {
                        score += 55
                        matchedViaNotesOnly = true
                        matchedTerms.append(token)
                    } else if entry.searchLower.contains(token) {
                        score += 48
                        matchedTerms.append(token)
                    } else if token.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) {
                        if entry.pinyinFull.contains(token) {
                            score += 42
                            matchedTerms.append(token)
                        } else if entry.pinyinInitials.contains(token) {
                            score += 34
                            matchedTerms.append(token)
                        } else {
                            matchedAll = false
                            break
                        }
                    } else {
                        matchedAll = false
                        break
                    }
                }

                if !matchedAll { continue }

                // Boost board title hits and tag/role hits
                if entry.elementID == nil { score += 35 }
                if !parsed.requiredTags.isEmpty { score += 30 }
                if !parsed.requiredRoles.isEmpty { score += 30 }

                let snippet = buildSnippet(for: entry, tokens: parsed.textTokens, matchedViaNotesOnly: matchedViaNotesOnly)
                let badge = matchedViaNotesOnly && entry.category != .note ? "备注" : entry.badge

                hits.append(
                    SearchHit(
                        score: score,
                        boardTitle: entry.boardTitle,
                        boardURL: entry.boardURL,
                        folderPath: entry.folderPath,
                        pageID: entry.pageID,
                        pageName: entry.pageName,
                        elementID: entry.elementID,
                        elementKind: entry.elementKind,
                        category: matchedViaNotesOnly ? .note : entry.category,
                        badge: badge,
                        snippet: snippet,
                        matchedTerms: matchedTerms
                    )
                )
            }
        }

        hits.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            return $0.boardTitle.localizedCaseInsensitiveCompare($1.boardTitle) == .orderedAscending
        }
        return Array(hits.prefix(limit))
    }

    /// Returns best matching hit per board URL so the Gallery can filter & show matched snippets per card!
    public func bestHitPerBoard(for query: String) -> [URL: SearchHit] {
        let allHits = search(query: query, category: .all, limit: 200)
        var best: [URL: SearchHit] = [:]
        for hit in allHits {
            let canonical = hit.boardURL.standardizedFileURL
            if let existing = best[canonical] {
                if hit.score > existing.score { best[canonical] = hit }
            } else {
                best[canonical] = hit
            }
        }
        return best
    }

    private func buildSnippet(for entry: Entry, tokens: [String], matchedViaNotesOnly: Bool) -> String {
        if entry.elementID == nil {
            return entry.folderPath.isEmpty ? entry.boardTitle : "\(entry.boardTitle) · \(entry.folderPath)"
        }
        if entry.category == .table {
            let matchingCells = entry.tableCells.filter { cell in
                let lc = cell.lowercased()
                return tokens.contains { lc.contains($0) }
            }
            if !matchingCells.isEmpty {
                return matchingCells.prefix(3).joined(separator: " · ")
            }
            return entry.tableCells.prefix(3).joined(separator: " · ")
        }
        if matchedViaNotesOnly && !entry.notesText.isEmpty {
            let cleanNotes = entry.notesText.replacingOccurrences(of: "\n", with: " ")
            let prefix = entry.primaryText.isEmpty ? "" : "\(entry.primaryText.replacingOccurrences(of: "\n", with: " ").prefix(14))："
            return "\(prefix)\(cleanNotes.prefix(56))"
        }
        if !entry.primaryText.isEmpty {
            return entry.primaryText.replacingOccurrences(of: "\n", with: " ")
        }
        if !entry.tags.isEmpty {
            return entry.tags.map { "#\($0)" }.joined(separator: " ")
        }
        return entry.roleName
    }
}
