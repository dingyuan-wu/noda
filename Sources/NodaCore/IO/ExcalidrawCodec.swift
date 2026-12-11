import Foundation

/// Bidirectional interoperability with `.excalidraw` JSON files.
public enum ExcalidrawCodec {
    public struct ExcalidrawFile: Codable, Sendable {
        public var type: String
        public var version: Int
        public var source: String
        public var elements: [ExcalidrawElement]
    }

    public struct ExcalidrawElement: Codable, Sendable {
        public var id: String
        public var type: String
        public var x: Double
        public var y: Double
        public var width: Double
        public var height: Double
        public var strokeColor: String?
        public var backgroundColor: String?
        public var fillStyle: String?
        public var strokeWidth: Double?
        public var strokeStyle: String?
        public var roughness: Double?
        public var opacity: Double?
        public var seed: Int?
        public var text: String?
        public var fontSize: Double?
        public var textAlign: String?
        public var verticalAlign: String?
        public var points: [[Double]]?
        public var isDeleted: Bool?
        public var containerId: String?
        public var groupIds: [String]?
    }

    public static func exportData(from document: BoardDocument) throws -> Data {
        var out: [ExcalidrawElement] = []
        for element in document.sortedElements {
            let exType: String
            switch element.kind {
            case .rectangle, .roundedRectangle, .stickyNote, .frame, .database, .image, .mindMapNode, .table:
                exType = "rectangle"
            case .ellipse:
                exType = "ellipse"
            case .diamond:
                exType = "diamond"
            case .text:
                exType = "text"
            case .arrow:
                exType = "arrow"
            case .line:
                exType = "line"
            case .freehand:
                exType = "freedraw"
            }

            let box = element.boundingBox
            let relPoints: [[Double]]?
            if element.kind.isConnector || element.kind == .freehand {
                let origin = element.points.first ?? box.origin
                relPoints = element.points.map { [$0.x - origin.x, $0.y - origin.y] }
            } else {
                relPoints = nil
            }

            let origin = (element.kind.isConnector || element.kind == .freehand)
                ? (element.points.first ?? box.origin)
                : box.origin

            let exElement = ExcalidrawElement(
                id: element.id.uuidString,
                type: exType,
                x: origin.x,
                y: origin.y,
                width: box.width,
                height: box.height,
                strokeColor: element.strokeColor.hex,
                backgroundColor: element.fillColor.isClear ? "transparent" : element.fillColor.hex,
                fillStyle: mapFillStyleToExcalidraw(element.fillStyle),
                strokeWidth: element.strokeWidth,
                strokeStyle: element.strokeStyle.rawValue,
                roughness: document.renderStyle == .architectural ? 0 : element.roughness,
                opacity: element.opacity * 100,
                seed: Int(truncatingIfNeeded: element.seed & 0x7FFF_FFFF),
                text: element.kind == .text ? element.text : nil,
                fontSize: element.kind == .text ? element.fontSize : nil,
                textAlign: element.kind == .text ? element.textAlignment.rawValue : nil,
                verticalAlign: element.kind == .text ? element.textVerticalAlignment.rawValue : nil,
                points: relPoints,
                isDeleted: false,
                containerId: nil,
                groupIds: element.groupIDs.isEmpty ? nil : element.groupIDs.map(\.uuidString)
            )
            out.append(exElement)

            if element.kind != .text && !element.text.isEmpty {
                let textHeight = element.fontSize * 1.4
                let labelY: Double
                switch element.textVerticalAlignment {
                case .top:
                    labelY = box.y + 10
                case .middle:
                    labelY = box.midY - textHeight * 0.5
                case .bottom:
                    labelY = max(box.y + 10, box.maxY - textHeight - 10)
                }
                let label = ExcalidrawElement(
                    id: UUID().uuidString,
                    type: "text",
                    x: box.x + 10,
                    y: labelY,
                    width: max(box.width - 20, 40),
                    height: textHeight,
                    strokeColor: (element.textColor ?? element.strokeColor).hex,
                    backgroundColor: "transparent",
                    fillStyle: "solid",
                    strokeWidth: 1,
                    strokeStyle: "solid",
                    roughness: 1,
                    opacity: 100,
                    seed: Int(truncatingIfNeeded: element.seed & 0x7FFF_FFFF),
                    text: element.text,
                    fontSize: element.fontSize,
                    textAlign: element.textAlignment.rawValue,
                    verticalAlign: element.textVerticalAlignment.rawValue,
                    points: nil,
                    isDeleted: false,
                    containerId: element.id.uuidString,
                    groupIds: element.groupIDs.isEmpty ? nil : element.groupIDs.map(\.uuidString)
                )
                out.append(label)
            }
        }

        let file = ExcalidrawFile(
            type: "excalidraw",
            version: 2,
            source: "https://github.com/woodti/noda",
            elements: out
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(file)
    }

    public static func importDocument(from data: Data, title: String = "Imported Excalidraw") throws -> BoardDocument {
        let file = try JSONDecoder().decode(ExcalidrawFile.self, from: data)
        let active = file.elements.filter { !($0.isDeleted ?? false) }

        var containerLabels: [String: ExcalidrawElement] = [:]
        for item in active where item.type == "text" {
            if let container = item.containerId, item.text != nil {
                containerLabels[container] = item
            }
        }

        var elements: [CanvasElement] = []
        var z = 1
        for item in active {
            if item.type == "text", item.containerId != nil {
                continue
            }

            let kind: ElementKind
            switch item.type {
            case "rectangle": kind = .rectangle
            case "ellipse": kind = .ellipse
            case "diamond": kind = .diamond
            case "text": kind = .text
            case "arrow": kind = .arrow
            case "line": kind = .line
            case "freedraw": kind = .freehand
            default: continue
            }

            let worldPoints: [Point2D]
            if let pts = item.points, !pts.isEmpty {
                worldPoints = pts.compactMap { pair in
                    guard pair.count >= 2 else { return nil }
                    return Point2D(x: item.x + pair[0], y: item.y + pair[1])
                }
            } else if kind.isConnector {
                worldPoints = [Point2D(x: item.x, y: item.y), Point2D(x: item.x + item.width, y: item.y + item.height)]
            } else {
                worldPoints = []
            }

            let stroke = CanvasColor(hex: item.strokeColor ?? CanvasColor.ink.hex)
            let fill: CanvasColor
            if let bg = item.backgroundColor, bg != "transparent", !bg.isEmpty {
                fill = CanvasColor(hex: bg)
            } else {
                fill = .clear
            }

            let boundLabel = containerLabels[item.id]
            let importedHAlign = TextHorizontalAlignment(rawValue: item.textAlign ?? boundLabel?.textAlign ?? "")
                ?? ((kind == .text || kind == .frame) ? .left : .center)
            let importedVAlign = TextVerticalAlignment(rawValue: item.verticalAlign ?? boundLabel?.verticalAlign ?? "") ?? .middle
            let importedGroupIDs = (item.groupIds ?? []).compactMap(UUID.init(uuidString:))

            let elID = UUID(uuidString: item.id) ?? UUID()
            let elFrame = Rect2D(x: item.x, y: item.y, width: max(item.width, 20), height: max(item.height, 20))
            let elText = item.text ?? boundLabel?.text ?? ""
            let elFontSize = item.fontSize ?? boundLabel?.fontSize ?? 16
            let elOpacity = min(max((item.opacity ?? 100) / 100.0, 0.05), 1.0)
            let elSeed = item.seed.map { UInt64(abs($0)) }

            let el = CanvasElement(
                id: elID,
                kind: kind,
                frame: elFrame,
                points: worldPoints,
                text: elText,
                fontSize: elFontSize,
                textAlignment: importedHAlign,
                textVerticalAlignment: importedVAlign,
                strokeColor: stroke,
                fillColor: fill,
                fillStyle: mapFillStyleFromExcalidraw(item.fillStyle),
                strokeWidth: item.strokeWidth ?? 2,
                strokeStyle: StrokeStyleKind(rawValue: item.strokeStyle ?? "solid") ?? .solid,
                roughness: item.roughness ?? 1.0,
                opacity: elOpacity,
                seed: elSeed,
                zIndex: z,
                groupIDs: importedGroupIDs
            )
            elements.append(el)
            z += 1
        }

        return BoardDocument(title: title, renderStyle: .sketchy, elements: elements)
    }

    private static func mapFillStyleToExcalidraw(_ style: FillStyle) -> String {
        switch style {
        case .hachure: return "hachure"
        case .crossHatch: return "cross-hatch"
        case .solid: return "solid"
        case .none: return "solid"
        }
    }

    private static func mapFillStyleFromExcalidraw(_ raw: String?) -> FillStyle {
        switch raw {
        case "cross-hatch": return .crossHatch
        case "solid": return .solid
        default: return .hachure
        }
    }
}
