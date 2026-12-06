import NodaCore
import SwiftUI

struct MermaidSheet: View {
    @Bindable var store: BoardStore
    @Environment(\.dismiss) private var dismiss

    @State private var mermaidSource: String = ""
    @State private var replaceCanvas: Bool = false
    @State private var previewStats: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Mermaid 双向工作室", systemImage: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 16, weight: .semibold))
                Spacer()
                Button("从当前画布导出") {
                    mermaidSource = MermaidEngine.export(document: store.document)
                    updateStats()
                }
                .controlSize(.small)

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(mermaidSource, forType: .string)
                    store.statusMessage = "已复制 Mermaid 代码"
                } label: {
                    Label("复制", systemImage: "doc.on.doc")
                }
                .controlSize(.small)

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.title3)
                }
                .buttonStyle(.plain)
            }

            Text("支持 flowchart / graph (TD, LR, RL, BT)、subgraph 分组、矩形/圆角/菱形判断/圆柱数据库/圆形节点及带标签连线。")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $mermaidSource)
                .font(.system(size: 13, design: .monospaced))
                .frame(minHeight: 280)
                .padding(8)
                .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
                .onChange(of: mermaidSource) { _, _ in
                    updateStats()
                }

            HStack {
                Text(previewStats)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Toggle("替换当前画布", isOn: $replaceCanvas)
                    .font(.caption)
                Button("解析并自动排版上画板") {
                    let origin: Point2D
                    if replaceCanvas || store.document.elements.isEmpty {
                        origin = Point2D(x: 80, y: 80)
                    } else if let bounds = store.document.contentBounds {
                        origin = Point2D(x: bounds.maxX + 120, y: bounds.minY)
                    } else {
                        origin = Point2D(x: 80, y: 80)
                    }

                    let elements = MermaidEngine.generateElements(
                        from: mermaidSource,
                        origin: origin,
                        baseZIndex: store.nextZIndex(),
                        renderStyle: store.document.renderStyle
                    )
                    if !elements.isEmpty {
                        store.addElements(elements, replaceExisting: replaceCanvas)
                        store.statusMessage = "已从 Mermaid 生成 \(elements.count) 个元素"
                        dismiss()
                    }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 640, height: 470)
        .onAppear {
            mermaidSource = MermaidEngine.export(document: store.document)
            updateStats()
        }
    }

    private func updateStats() {
        let parsed = MermaidEngine.parse(mermaidSource)
        previewStats = "识别到 \(parsed.nodes.count) 个节点 · \(parsed.edges.count) 条连线 · \(parsed.subgraphs.count) 个分组 (\(parsed.direction.rawValue))"
    }
}
