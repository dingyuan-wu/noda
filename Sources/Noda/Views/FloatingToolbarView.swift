import NodaCore
import SwiftUI

struct FloatingToolbarView: View {
    @Bindable var store: BoardStore
    var glassNamespace: Namespace.ID
    @State private var lastShapeTool: CanvasTool = .roundedRectangle
    @State private var showShapePicker = false

    private let shapeTools: [CanvasTool] = [.rectangle, .roundedRectangle, .ellipse, .diamond, .database]

    private var isShapeToolActive: Bool {
        shapeTools.contains(store.activeTool)
    }

    var body: some View {
        HStack(spacing: 4) {
                toolButton(.select)
                toolButton(.hand)

                Divider().frame(height: 18).padding(.horizontal, 2)

                // Grouped Shapes button + dropdown popover (keeps dock ultra-clean & spacious!)
                HStack(spacing: 1) {
                    Button {
                        store.activeTool = isShapeToolActive ? store.activeTool : lastShapeTool
                    } label: {
                        let shown = isShapeToolActive ? store.activeTool : lastShapeTool
                        ZStack(alignment: .bottomTrailing) {
                            Image(systemName: shown.systemImage)
                                .font(.system(size: 14, weight: isShapeToolActive ? .semibold : .medium))
                                .frame(width: 30, height: 28)
                            Text(shown.shortcutKey)
                                .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                                .opacity(isShapeToolActive ? 0.85 : 0.35)
                                .padding(.trailing, 2)
                                .padding(.bottom, 1)
                        }
                        .foregroundStyle(isShapeToolActive ? Color.white : Color.primary)
                        .background(
                            RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                                .fill(isShapeToolActive ? Color.accentColor : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                    .help("图形（R 矩形 / U 圆角 / O 椭圆 / D 菱形 / B 数据库）")

                    Button {
                        showShapePicker.toggle()
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 14, height: 26)
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $showShapePicker, arrowEdge: .bottom) {
                        HStack(spacing: 6) {
                            ForEach(shapeTools) { st in
                                Button {
                                    lastShapeTool = st
                                    store.activeTool = st
                                    showShapePicker = false
                                } label: {
                                    VStack(spacing: 3) {
                                        Image(systemName: st.systemImage)
                                            .font(.system(size: 15))
                                            .frame(width: 34, height: 28)
                                        Text("\(st.title) \(st.shortcutKey)")
                                            .font(.system(size: 9.5))
                                    }
                                    .padding(6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(store.activeTool == st ? Color.accentColor.opacity(0.18) : Color.clear)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(8)
                    }
                }

                toolButton(.arrow)
                toolButton(.line)
                toolButton(.freehand)
                toolButton(.text)

                Divider().frame(height: 18).padding(.horizontal, 2)

                toolButton(.stickyNote)
                toolButton(.mindMap)
                toolButton(.table)
                toolButton(.frame)
            }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .glassEffect(.regular.interactive(), in: .capsule)
        .glassEffectID("top-dock", in: glassNamespace)
        .onChange(of: store.activeTool) { _, newTool in
            if shapeTools.contains(newTool) {
                lastShapeTool = newTool
            }
        }
    }

    private func toolButton(_ tool: CanvasTool) -> some View {
        let isSelected = store.activeTool == tool
        return Button {
            store.activeTool = tool
        } label: {
            ZStack(alignment: .bottomTrailing) {
                Image(systemName: tool.systemImage)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .medium))
                    .frame(width: 31, height: 28)

                Text(tool.shortcutKey)
                    .font(.system(size: 7.5, weight: .semibold, design: .monospaced))
                    .opacity(isSelected ? 0.85 : 0.35)
                    .padding(.trailing, 2)
                    .padding(.bottom, 1)
            }
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
        }
        .buttonStyle(.plain)
        .help("\(tool.title) (\(tool.shortcutKey))")
    }
}

struct BottomOverlayBarsView: View {
    @Bindable var store: BoardStore
    @State private var renamingPageID: UUID?
    @State private var renameDraft: String = ""
    @Namespace private var bottomGlassNS

    var body: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(alignment: .bottom, spacing: 10) {
                // Left: Undo/Redo + Zoom controls
                HStack(spacing: 5) {
                    Button { store.undo() } label: {
                        Image(systemName: "arrow.uturn.backward")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canUndo)
                    .help("撤销 (⌘Z)")

                    Button { store.redo() } label: {
                        Image(systemName: "arrow.uturn.forward")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .disabled(!store.canRedo)
                    .help("重做 (⇧⌘Z)")

                    Divider().frame(height: 15)

                    Button { store.zoom(by: 0.85) } label: {
                        Image(systemName: "minus")
                            .frame(width: 20, height: 24)
                    }
                    .buttonStyle(.plain)

                    Button { store.resetZoom() } label: {
                        Text("\(Int((store.document.viewport.zoom * 100).rounded()))%")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                            .frame(minWidth: 40)
                    }
                    .buttonStyle(.plain)
                    .help("重置缩放 (⌘0)")

                    Button { store.zoom(by: 1.18) } label: {
                        Image(systemName: "plus")
                            .frame(width: 20, height: 24)
                    }
                    .buttonStyle(.plain)

                    Button { store.zoomToFit() } label: {
                        Image(systemName: "viewfinder")
                            .frame(width: 24, height: 24)
                    }
                    .buttonStyle(.plain)
                    .help("适配全部内容 (⌘1)")
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("bottom-zoom", in: bottomGlassNS)

                // Center-left: Multi-Page Tabs Pill
                HStack(spacing: 4) {
                    ForEach(store.document.pages) { page in
                        let isActive = page.id == store.document.activePageID
                        if renamingPageID == page.id {
                            TextField("页名", text: $renameDraft)
                                .textFieldStyle(.plain)
                                .font(.system(size: 11.5, weight: .medium))
                                .frame(width: 72)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.accentColor.opacity(0.16), in: Capsule())
                                .onSubmit {
                                    store.renamePage(page.id, to: renameDraft)
                                    renamingPageID = nil
                                }
                        } else {
                            Button {
                                store.selectPage(page.id)
                            } label: {
                                Text(page.name)
                                    .font(.system(size: 11.5, weight: isActive ? .semibold : .regular))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4)
                                    .background(
                                        Capsule().fill(isActive ? Color.accentColor.opacity(0.18) : Color.clear)
                                    )
                                    .foregroundStyle(isActive ? Color.accentColor : Color.primary)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("重命名") {
                                    renameDraft = page.name
                                    renamingPageID = page.id
                                }
                                Button("复制当前页") {
                                    store.selectPage(page.id)
                                    store.duplicateActivePage()
                                }
                                if store.document.pages.count > 1 {
                                    Divider()
                                    Button("删除此页", role: .destructive) {
                                        store.deletePage(page.id)
                                    }
                                }
                            }
                        }
                    }

                    Button {
                        store.addPage()
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .semibold))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.plain)
                    .help("新建分页 (⌘T)")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("bottom-pages", in: bottomGlassNS)

                Spacer()

                if let message = store.statusMessage {
                    Text(message)
                        .font(.system(size: 11.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .glassEffect(.regular, in: .capsule)
                        .glassEffectID("bottom-toast", in: bottomGlassNS)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                        .task(id: message) {
                            try? await Task.sleep(for: .seconds(2.8))
                            if store.statusMessage == message {
                                withAnimation(.snappy) { store.statusMessage = nil }
                            }
                        }
                }

                Spacer()

                // Right: Style Switcher + Mermaid Glass Pill + Tinted Liquid Glass AI CTA Pill
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        Picker("渲染风格", selection: Binding(
                            get: { store.document.renderStyle },
                            set: { store.setRenderStyle($0) }
                        )) {
                            Text("手绘").tag(RenderStyle.sketchy)
                            Text("架构").tag(RenderStyle.architectural)
                        }
                        .labelsHidden()
                        .pickerStyle(.segmented)
                        .frame(width: 100)
                        .help("切换 Excalidraw 手绘风 / Draw.io 精准架构风")

                        Button {
                            store.isMermaidSheetVisible = true
                        } label: {
                            Label("Mermaid", systemImage: "chevron.left.forwardslash.chevron.right")
                                .font(.system(size: 11.5, weight: .medium))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.plain)
                        .help("Mermaid 双向工作室 (⇧⌘M)")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .glassEffect(.regular.interactive(), in: .capsule)
                    .glassEffectID("bottom-style", in: bottomGlassNS)

                    Button {
                        store.isAISheetVisible = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles")
                            Text("AI & Skills")
                            if !store.activeSkillIDs.isEmpty {
                                Text("\(store.activeSkillIDs.count)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.white.opacity(0.24), in: Capsule())
                            }
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.tint(.accentColor).interactive(), in: .capsule)
                    .glassEffectID("bottom-ai", in: bottomGlassNS)
                    .help("打开 AI & Skills 架构工作室 (⇧⌘A)")
                }
            }
            .animation(.snappy(duration: 0.26), value: store.statusMessage)
            .padding(.horizontal, 16)
            .padding(.bottom, 14)
        }
    }
}
