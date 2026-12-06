import Foundation

public enum MindMapLayoutStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case balanced
    case rightTree
    case downTree

    public var id: String { rawValue }

    public var chineseName: String {
        switch self {
        case .balanced: return "左右平衡"
        case .rightTree: return "右侧展开"
        case .downTree: return "向下组织"
        }
    }
}

public struct TableData: Codable, Hashable, Sendable {
    public var rows: [[String]]
    public var columnWeights: [Double]
    public var hasHeaderRow: Bool
    public var hasHeaderColumn: Bool
    public var stripedRows: Bool
    public var headerColor: CanvasColor

    public init(
        rows: [[String]] = TableData.defaultRows,
        columnWeights: [Double] = [],
        hasHeaderRow: Bool = true,
        hasHeaderColumn: Bool = false,
        stripedRows: Bool = true,
        headerColor: CanvasColor = .fillBlue
    ) {
        self.rows = rows.isEmpty ? Self.defaultRows : rows
        let cols = self.rows.map(\.count).max() ?? 1
        self.columnWeights = columnWeights.count == cols ? columnWeights : Array(repeating: 1.0, count: cols)
        self.hasHeaderRow = hasHeaderRow
        self.hasHeaderColumn = hasHeaderColumn
        self.stripedRows = stripedRows
        self.headerColor = headerColor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let decodedRows = try c.decodeIfPresent([[String]].self, forKey: .rows) ?? Self.defaultRows
        rows = decodedRows.isEmpty ? Self.defaultRows : decodedRows
        let cols = rows.map(\.count).max() ?? 1
        let weights = try c.decodeIfPresent([Double].self, forKey: .columnWeights) ?? []
        columnWeights = weights.count == cols ? weights : Array(repeating: 1.0, count: cols)
        hasHeaderRow = try c.decodeIfPresent(Bool.self, forKey: .hasHeaderRow) ?? true
        hasHeaderColumn = try c.decodeIfPresent(Bool.self, forKey: .hasHeaderColumn) ?? false
        stripedRows = try c.decodeIfPresent(Bool.self, forKey: .stripedRows) ?? true
        headerColor = try c.decodeIfPresent(CanvasColor.self, forKey: .headerColor) ?? .fillBlue
    }

    public var normalizedColumnFractions: [Double] {
        let cols = max(colCount, 1)
        let weights = columnWeights.count == cols ? columnWeights : Array(repeating: 1.0, count: cols)
        let sum = max(weights.reduce(0, +), 0.001)
        return weights.map { max($0, 0.15) / sum }
    }

    public static let defaultRows: [[String]] = [
        ["模块", "负责人", "状态", "备注"],
        ["渲染引擎", "Core", "已完成", "手绘 / 架构双风格"],
        ["AI & Skills", "AI", "进行中", "DeepSeek Flash"],
        ["思维导图 & 表格", "UX", "已上线", "支持快捷编辑"],
    ]

    public var rowCount: Int { rows.count }
    public var colCount: Int { rows.map(\.count).max() ?? 1 }

    public func cell(row: Int, col: Int) -> String {
        guard rows.indices.contains(row), rows[row].indices.contains(col) else { return "" }
        return rows[row][col]
    }

    public mutating func setCell(row: Int, col: Int, value: String) {
        guard row >= 0, col >= 0 else { return }
        while rows.count <= row {
            rows.append(Array(repeating: "", count: max(colCount, col + 1)))
        }
        let targetCols = max(colCount, col + 1)
        for r in rows.indices where rows[r].count < targetCols {
            rows[r].append(contentsOf: Array(repeating: "", count: targetCols - rows[r].count))
        }
        rows[row][col] = value
    }

    public mutating func addRow(values: [String]? = nil) {
        let cols = max(colCount, 1)
        var newRow = values ?? Array(repeating: "", count: cols)
        if newRow.count < cols {
            newRow.append(contentsOf: Array(repeating: "", count: cols - newRow.count))
        }
        rows.append(Array(newRow.prefix(cols)))
    }

    public mutating func removeLastRow() {
        guard rows.count > 1 else { return }
        rows.removeLast()
    }

    public mutating func addColumn(header: String = "") {
        let idx = colCount + 1
        for r in rows.indices {
            if r == 0 && hasHeaderRow {
                rows[r].append(header.isEmpty ? "列 \(idx)" : header)
            } else {
                rows[r].append("")
            }
        }
        columnWeights.append(1.0)
    }

    public mutating func removeLastColumn() {
        guard colCount > 1 else { return }
        for r in rows.indices where rows[r].count > 1 {
            rows[r].removeLast()
        }
        if columnWeights.count > 1 {
            columnWeights.removeLast()
        }
    }

    public func allSearchableText() -> String {
        rows.flatMap { $0 }.joined(separator: " ")
    }

    /// Exports table to clean GitHub-Flavored Markdown table syntax.
    public func toMarkdown() -> String {
        let cols = max(colCount, 1)
        var lines: [String] = []
        for (rIdx, row) in rows.enumerated() {
            let cells = (0..<cols).map { c in
                (row.indices.contains(c) ? row[c] : "")
                    .replacingOccurrences(of: "|", with: "\\|")
                    .replacingOccurrences(of: "\n", with: " ")
            }
            lines.append("| " + cells.joined(separator: " | ") + " |")
            if rIdx == 0 {
                lines.append("| " + Array(repeating: "---", count: cols).joined(separator: " | ") + " |")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// Parses a Markdown pipe table into `TableData`, returning `nil` if text is not a valid table.
    public static func fromMarkdown(_ text: String) -> TableData? {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { $0.contains("|") }
        guard lines.count >= 2 else { return nil }

        var parsedRows: [[String]] = []
        for line in lines {
            var trimmed = line
            if trimmed.hasPrefix("|") { trimmed.removeFirst() }
            if trimmed.hasSuffix("|") { trimmed.removeLast() }
            let cells = trimmed.split(separator: "|", omittingEmptySubsequences: false)
                .map { $0.trimmingCharacters(in: .whitespaces) }
            // Skip separator row like | --- | :---: |
            let isSeparator = !cells.isEmpty && cells.allSatisfy { cell in
                let stripped = cell.replacingOccurrences(of: "-", with: "")
                    .replacingOccurrences(of: ":", with: "")
                    .trimmingCharacters(in: .whitespaces)
                return stripped.isEmpty && cell.contains("-")
            }
            if isSeparator { continue }
            if !cells.isEmpty {
                parsedRows.append(cells)
            }
        }

        guard parsedRows.count >= 2 else { return nil }
        let maxCols = parsedRows.map(\.count).max() ?? 1
        guard maxCols >= 2 else { return nil }
        let normalized = parsedRows.map { row -> [String] in
            row.count < maxCols ? row + Array(repeating: "", count: maxCols - row.count) : row
        }
        return TableData(rows: normalized, hasHeaderRow: true, stripedRows: true)
    }
}
