import Foundation

/// Exports a BoardDocument into a clean standalone SVG document.
public enum SVGExporter {
    public static func exportSVG(for document: BoardDocument, padding: Double = 36) -> String {
        let bounds = document.contentBounds ?? Rect2D(x: 0, y: 0, width: 800, height: 600)
        let viewBox = bounds.insetBy(dx: -padding, dy: -padding)

        var lines: [String] = []
        lines.append(#"<?xml version="1.0" encoding="UTF-8"?>"#)
        lines.append(
            String(
                format: #"<svg xmlns="http://www.w3.org/2000/svg" viewBox="%.1f %.1f %.1f %.1f" width="%.0f" height="%.0f">"#,
                viewBox.x, viewBox.y, max(viewBox.width, 100), max(viewBox.height, 100),
                max(viewBox.width, 100), max(viewBox.height, 100)
            )
        )
        let bgHex = document.resolvedBackgroundColor(systemDarkMode: false).hex
        lines.append("  <rect x=\"\(Int(viewBox.x))\" y=\"\(Int(viewBox.y))\" width=\"\(Int(max(viewBox.width, 100)))\" height=\"\(Int(max(viewBox.height, 100)))\" fill=\"\(bgHex)\"/>")

        let hiddenMindMap = MindMapLayoutEngine.hiddenNodeIDs(in: document.elements)
        let byID = Dictionary(uniqueKeysWithValues: document.elements.map { ($0.id, $0) })

        // Mind map curved Bezier branches
        for child in document.sortedElements where child.kind == .mindMapNode {
            guard !hiddenMindMap.contains(child.id),
                  let pid = child.mindMapParentID,
                  !hiddenMindMap.contains(pid),
                  let parent = byID[pid] else { continue }
            let pBox = parent.frame.standardized
            let cBox = child.frame.standardized
            let goingRight = cBox.midX >= pBox.midX
            let start = Point2D(x: goingRight ? pBox.maxX : pBox.minX, y: pBox.midY)
            let end = Point2D(x: goingRight ? cBox.minX : cBox.maxX, y: cBox.midY)
            let dx = max(abs(end.x - start.x) * 0.55, 30) * (goingRight ? 1 : -1)
            lines.append(
                String(
                    format: #"  <path d="M%.1f %.1f C%.1f %.1f, %.1f %.1f, %.1f %.1f" fill="none" stroke="%@" stroke-width="%.1f" stroke-linecap="round"/>"#,
                    start.x, start.y, start.x + dx, start.y, end.x - dx, end.y, end.x, end.y,
                    child.strokeColor.hex, child.mindMapLevel <= 1 ? 2.4 : 1.8
                )
            )
        }

        for element in document.sortedElements {
            if hiddenMindMap.contains(element.id) { continue }
            let stroke = element.strokeColor.hex
            let fill = (element.fillStyle == .none || element.fillColor.isClear) ? "none" : element.fillColor.hex
            let dash = dashAttr(for: element.strokeStyle)
            let box = element.boundingBox

            switch element.kind {
            case .rectangle, .stickyNote, .frame:
                lines.append(
                    String(
                        format: #"  <rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%@" stroke="%@" stroke-width="%.1f" opacity="%.2f"%@/>"#,
                        box.x, box.y, box.width, box.height,
                        element.kind == .frame ? 12 : 4,
                        fill, stroke, element.strokeWidth, element.opacity, dash
                    )
                )
            case .roundedRectangle, .mindMapNode:
                lines.append(
                    String(
                        format: #"  <rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%@" stroke="%@" stroke-width="%.1f" opacity="%.2f"%@/>"#,
                        box.x, box.y, box.width, box.height,
                        element.cornerRadius,
                        fill, stroke, element.strokeWidth, element.opacity, dash
                    )
                )
            case .table:
                let table = element.tableData ?? TableData()
                let rCount = max(table.rowCount, 1)
                let cCount = max(table.colCount, 1)
                let cellW = box.width / Double(cCount)
                let cellH = box.height / Double(rCount)
                lines.append(
                    String(
                        format: ##"  <rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="8" fill="#FFFFFF" stroke="%@" stroke-width="%.1f"/>"##,
                        box.x, box.y, box.width, box.height, stroke, element.strokeWidth
                    )
                )
                if table.hasHeaderRow {
                    lines.append(
                        String(
                            format: #"  <rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%@" opacity="0.8"/>"#,
                            box.x, box.y, box.width, cellH, table.headerColor.hex
                        )
                    )
                }
                for r in 1..<rCount {
                    let y = box.y + Double(r) * cellH
                    lines.append(String(format: #"  <line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%@" stroke-opacity="0.25"/>"#, box.minX, y, box.maxX, y, stroke))
                }
                for c in 1..<cCount {
                    let x = box.x + Double(c) * cellW
                    lines.append(String(format: #"  <line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%@" stroke-opacity="0.25"/>"#, x, box.minY, x, box.maxY, stroke))
                }
                for r in 0..<rCount {
                    for c in 0..<cCount {
                        let txt = escapeXML(table.cell(row: r, col: c))
                        if !txt.isEmpty {
                            let cx = box.x + (Double(c) + 0.5) * cellW
                            let cy = box.y + (Double(r) + 0.5) * cellH
                            lines.append(String(format: #"  <text x="%.1f" y="%.1f" text-anchor="middle" dominant-baseline="central" font-family="-apple-system, sans-serif" font-size="%.1f" fill="%@">%@</text>"#, cx, cy, element.fontSize - 1, stroke, txt))
                        }
                    }
                }
            case .ellipse:
                lines.append(
                    String(
                        format: #"  <ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="%@" stroke="%@" stroke-width="%.1f" opacity="%.2f"%@/>"#,
                        box.midX, box.midY, box.width / 2, box.height / 2,
                        fill, stroke, element.strokeWidth, element.opacity, dash
                    )
                )
            case .diamond:
                let pts = "\(box.midX),\(box.minY) \(box.maxX),\(box.midY) \(box.midX),\(box.maxY) \(box.minX),\(box.midY)"
                lines.append(
                    #"  <polygon points="\#(pts)" fill="\#(fill)" stroke="\#(stroke)" stroke-width="\#(element.strokeWidth)" opacity="\#(element.opacity)"\#(dash)/>"#
                )
            case .database:
                let ry = min(box.height * 0.16, 18.0)
                lines.append(
                    String(
                        format: #"  <rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" rx="%.1f" fill="%@" stroke="%@" stroke-width="%.1f" opacity="%.2f"/>"#,
                        box.x, box.y + ry, box.width, max(box.height - ry * 2, 10), 4,
                        fill, stroke, element.strokeWidth, element.opacity
                    )
                )
                lines.append(
                    String(
                        format: #"  <ellipse cx="%.1f" cy="%.1f" rx="%.1f" ry="%.1f" fill="%@" stroke="%@" stroke-width="%.1f"/>"#,
                        box.midX, box.y + ry, box.width / 2, ry, fill, stroke, element.strokeWidth
                    )
                )
            case .arrow, .line, .freehand:
                let pts = resolvedConnectorPoints(for: element, in: document)
                if pts.count >= 2 {
                    let d = pts.enumerated().map { idx, pt in
                        String(format: "%@%.1f %.1f", idx == 0 ? "M" : "L", pt.x, pt.y)
                    }.joined(separator: " ")
                    lines.append(
                        #"  <path d="\#(d)" fill="none" stroke="\#(stroke)" stroke-width="\#(element.strokeWidth)" stroke-linecap="round" stroke-linejoin="round" opacity="\#(element.opacity)"\#(dash)/>"#
                    )
                    if element.kind == .arrow, let prev = pts.dropLast().last, let end = pts.last {
                        let angle = atan2(end.y - prev.y, end.x - prev.x)
                        let headLen = 12.0
                        let p1 = Point2D(
                            x: end.x - headLen * cos(angle - .pi / 6),
                            y: end.y - headLen * sin(angle - .pi / 6)
                        )
                        let p2 = Point2D(
                            x: end.x - headLen * cos(angle + .pi / 6),
                            y: end.y - headLen * sin(angle + .pi / 6)
                        )
                        lines.append(
                            String(
                                format: #"  <path d="M%.1f %.1f L%.1f %.1f L%.1f %.1f" fill="none" stroke="%@" stroke-width="%.1f" stroke-linecap="round" stroke-linejoin="round"/>"#,
                                p1.x, p1.y, end.x, end.y, p2.x, p2.y, stroke, element.strokeWidth
                            )
                        )
                    }
                }
            case .image:
                if let data = document.resolvedImageData(for: element) {
                    let b64 = data.base64EncodedString()
                    lines.append(
                        String(
                            format: #"  <image x="%.1f" y="%.1f" width="%.1f" height="%.1f" href="data:image/png;base64,%@" preserveAspectRatio="xMidYMid meet"/>"#,
                            box.x, box.y, box.width, box.height, b64
                        )
                    )
                }
            case .text:
                break
            }

            if !element.text.isEmpty {
                let textLines = element.text.split(separator: "\n", omittingEmptySubsequences: false)
                let lineHeight = element.fontSize * 1.3
                let blockHeight = Double(max(textLines.count, 1)) * lineHeight
                let textHex = (element.textColor ?? element.strokeColor).hex

                let textX: Double
                let anchorAttr: String
                let startY: Double

                if element.kind.isConnector {
                    let pts = resolvedConnectorPoints(for: element, in: document)
                    let mid: Point2D
                    if let first = pts.first, let last = pts.last {
                        mid = Point2D(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2 - 8)
                    } else {
                        mid = box.center
                    }
                    textX = mid.x
                    anchorAttr = "middle"
                    startY = mid.y - (Double(textLines.count - 1) * lineHeight) / 2
                } else {
                    let padX = 12.0
                    let padY = element.kind == .database ? 22.0 : 12.0
                    switch element.textAlignment {
                    case .left:
                        textX = box.minX + padX
                        anchorAttr = "start"
                    case .center:
                        textX = box.midX
                        anchorAttr = "middle"
                    case .right:
                        textX = box.maxX - padX
                        anchorAttr = "end"
                    }

                    switch element.textVerticalAlignment {
                    case .top:
                        startY = box.minY + padY + lineHeight * 0.5
                    case .middle:
                        startY = box.midY - (Double(textLines.count - 1) * lineHeight) / 2
                    case .bottom:
                        startY = max(box.minY + padY + lineHeight * 0.5, box.maxY - padY - blockHeight + lineHeight * 0.5)
                    }
                }

                for (index, line) in textLines.enumerated() {
                    let escaped = escapeXML(String(line))
                    let y = startY + Double(index) * lineHeight
                    lines.append(
                        String(
                            format: #"  <text x="%.1f" y="%.1f" text-anchor="%@" dominant-baseline="central" font-family="-apple-system, BlinkMacSystemFont, sans-serif" font-size="%.1f" fill="%@">%@</text>"#,
                            textX, y, anchorAttr, element.fontSize, textHex, escaped
                        )
                    )
                }
            }
        }

        lines.append("</svg>")
        return lines.joined(separator: "\n")
    }

    private static func resolvedConnectorPoints(for element: CanvasElement, in document: BoardDocument) -> [Point2D] {
        var pts = element.points
        guard pts.count >= 2 else { return pts }
        if let startBinding = element.startBinding, let source = document.element(withID: startBinding.elementID) {
            pts[0] = source.anchorPoint(for: startBinding.anchor, toward: pts.last)
        }
        if let endBinding = element.endBinding, let target = document.element(withID: endBinding.elementID) {
            pts[pts.count - 1] = target.anchorPoint(for: endBinding.anchor, toward: pts.first)
        }
        return pts
    }

    private static func dashAttr(for style: StrokeStyleKind) -> String {
        switch style {
        case .solid: return ""
        case .dashed: return #" stroke-dasharray="8 6""#
        case .dotted: return #" stroke-dasharray="2 5""#
        }
    }

    private static func escapeXML(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
