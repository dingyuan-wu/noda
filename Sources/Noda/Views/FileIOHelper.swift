import AppKit
import NodaCore
import UniformTypeIdentifiers

@MainActor
enum FileIOHelper {
    static func openBoard(into store: BoardStore) {
        let panel = NSOpenPanel()
        panel.title = "打开 .noda 或导入 .excalidraw 文件"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        var types: [UTType] = [.json]
        if let nodaType = UTType(filenameExtension: "noda") { types.append(nodaType) }
        if let exType = UTType(filenameExtension: "excalidraw") { types.append(exType) }
        panel.allowedContentTypes = types

        if panel.runModal() == .OK, let url = panel.url {
            store.openBoard(at: url)
        }
    }

    static func saveAs(store: BoardStore) {
        let panel = NSSavePanel()
        panel.title = "另存为 .noda 画板"
        panel.nameFieldStringValue = "\(store.document.title).noda"
        if panel.runModal() == .OK, let url = panel.url {
            store.saveCurrentBoard(to: url)
        }
    }

    static func exportPNG(document: BoardDocument, store: BoardStore) {
        let panel = NSSavePanel()
        panel.title = "导出高清 PNG"
        panel.nameFieldStringValue = "\(document.title).png"
        panel.allowedContentTypes = [.png]
        if panel.runModal() == .OK, let url = panel.url {
            if let data = CanvasRenderer.renderPNGData(for: document, scale: 2.0, darkMode: false) {
                do {
                    try data.write(to: url, options: .atomic)
                    store.statusMessage = "已导出 PNG: \(url.lastPathComponent)"
                } catch {
                    store.statusMessage = "导出 PNG 失败：\(error.localizedDescription)"
                }
            }
        }
    }

    static func exportSVG(document: BoardDocument, store: BoardStore) {
        let panel = NSSavePanel()
        panel.title = "导出矢量 SVG"
        panel.nameFieldStringValue = "\(document.title).svg"
        panel.allowedContentTypes = [.svg]
        if panel.runModal() == .OK, let url = panel.url {
            let svg = SVGExporter.exportSVG(for: document)
            do {
                try svg.write(to: url, atomically: true, encoding: .utf8)
                store.statusMessage = "已导出 SVG: \(url.lastPathComponent)"
            } catch {
                store.statusMessage = "导出 SVG 失败：\(error.localizedDescription)"
            }
        }
    }

    static func exportExcalidraw(document: BoardDocument, store: BoardStore) {
        let panel = NSSavePanel()
        panel.title = "导出为 .excalidraw"
        panel.nameFieldStringValue = "\(document.title).excalidraw"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                let data = try ExcalidrawCodec.exportData(from: document)
                try data.write(to: url, options: .atomic)
                store.statusMessage = "已导出 Excalidraw: \(url.lastPathComponent)"
            } catch {
                store.statusMessage = "导出失败：\(error.localizedDescription)"
            }
        }
    }
}
