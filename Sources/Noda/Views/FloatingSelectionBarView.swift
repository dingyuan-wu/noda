import NodaCore
import SwiftUI

/// FigJam / tldraw / Miro-style contextual floating Liquid Glass action pill for selected element(s).
struct FloatingSelectionBarView: View {
    @Bindable var store: BoardStore
    @State private var showStrokePopover = false
    @State private var showFillPopover = false

    private var active: CanvasElement? {
        store.selectedElements.first
    }

    var body: some View {
        if let active, store.editingElementID == nil {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 6) {
                    // Quick Stroke Color Dot
                    if active.kind != .image {
                        Button {
                            showStrokePopover.toggle()
                        } label: {
                            let c = active.strokeColor.rgba
                            Circle()
                                .strokeBorder(Color(red: c.r, green: c.g, blue: c.b), lineWidth: 2.8)
                                .background(Circle().fill(Color.primary.opacity(0.05)))
                                .frame(width: 18, height: 18)
                        }
                        .buttonStyle(.plain)
                        .help("描边颜色")
                        .popover(isPresented: $showStrokePopover, arrowEdge: .bottom) {
                            quickColorPopover(colors: CanvasColor.strokePalette, current: active.strokeColor) { col in
                                store.defaultStrokeColor = col
                                store.updateSelectedElements { $0.strokeColor = col }
                                showStrokePopover = false
                            }
                        }
                    }

                    // Quick Fill Color Dot
                    if active.kind.isClosedShape && active.kind != .image && active.kind != .table {
                        Button {
                            showFillPopover.toggle()
                        } label: {
                            let c = active.fillColor.rgba
                            ZStack {
                                Circle()
                                    .fill(active.fillColor.isClear ? Color.clear : Color(red: c.r, green: c.g, blue: c.b))
                                    .overlay(Circle().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1))
                                if active.fillColor.isClear {
                                    Rectangle()
                                        .fill(Color.red.opacity(0.75))
                                        .frame(width: 14, height: 1.5)
                                        .rotationEffect(.degrees(-45))
                                }
                            }
                            .frame(width: 18, height: 18)
                        }
                        .buttonStyle(.plain)
                        .help("填充颜色")
                        .popover(isPresented: $showFillPopover, arrowEdge: .bottom) {
                            quickColorPopover(colors: CanvasColor.fillPalette, current: active.fillColor) { col in
                                store.defaultFillColor = col
                                store.updateSelectedElements { $0.fillColor = col }
                                showFillPopover = false
                            }
                        }
                    }

                    // Contextual Mind Map actions
                    if store.selectedIDs.count == 1 && active.kind == .mindMapNode {
                        Divider().frame(height: 16)
                        Button { _ = store.addMindMapChild(to: active.id) } label: {
                            Label("子节点", systemImage: "plus")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .help("添加子节点 (Tab)")

                        Button { _ = store.addMindMapSibling(of: active.id) } label: {
                            Label("同级", systemImage: "arrow.turn.down.right")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.plain)
                        .help("添加同级节点 (⌘↩)")

                        Button { store.toggleMindMapCollapse(nodeID: active.id) } label: {
                            Image(systemName: active.isMindMapCollapsed ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.plain)
                        .help(active.isMindMapCollapsed ? "展开分支" : "收起分支")
                    }

                    // Contextual Table actions
                    if store.selectedIDs.count == 1 && active.kind == .table {
                        Divider().frame(height: 16)
                        Button { store.addTableRow(elementID: active.id) } label: {
                            Label("加行", systemImage: "plus.rectangle.portrait")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.plain)

                        Button { store.addTableColumn(elementID: active.id) } label: {
                            Label("加列", systemImage: "plus.rectangle")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(.plain)

                        Button { store.exportTableMarkdown(elementID: active.id) } label: {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 11.5))
                        }
                        .buttonStyle(.plain)
                        .help("复制为 Markdown 表格")
                    }

                    // Contextual Connector routing
                    if store.selectedIDs.count == 1 && active.kind.isConnector {
                        Divider().frame(height: 16)
                        Picker("", selection: Binding(
                            get: { active.routing },
                            set: { r in store.updateSelectedElements { $0.routing = r } }
                        )) {
                            Text("曲线").tag(ConnectorRouting.curved)
                            Text("正交").tag(ConnectorRouting.orthogonal)
                            Text("直线").tag(ConnectorRouting.straight)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 126)
                    }

                    // Multi-select quick align & group
                    if store.selectedIDs.count >= 2 {
                        Divider().frame(height: 16)
                        Button { store.alignSelected(.centerHorizontal) } label: {
                            Image(systemName: "align.horizontal.center")
                        }
                        .buttonStyle(.plain)
                        .help("水平居中对齐")

                        Button { store.alignSelected(.centerVertical) } label: {
                            Image(systemName: "align.vertical.center")
                        }
                        .buttonStyle(.plain)
                        .help("垂直居中对齐")

                        Button { store.groupSelectedElements() } label: {
                            Image(systemName: "square.on.square.intersection.dashed")
                        }
                        .buttonStyle(.plain)
                        .help("组合 (⌘G)")
                    }

                    Divider().frame(height: 16)

                    // Universal quick actions
                    Button { store.duplicateSelectedElements() } label: {
                        Image(systemName: "plus.square.on.square")
                            .font(.system(size: 12))
                    }
                    .buttonStyle(.plain)
                    .help("拷贝副本 (⌘D / Option+拖动)")

                    Button { store.toggleLockSelectedElements() } label: {
                        Image(systemName: active.isLocked ? "lock.fill" : "lock.open")
                            .font(.system(size: 12))
                            .foregroundStyle(active.isLocked ? Color.orange : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .help("锁定 / 解锁 (⌘L)")

                    if store.selectedIDs.count == 1 && !active.text.isEmpty {
                        Button { store.aiExpandSelectedNode() } label: {
                            Image(systemName: "sparkles")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Color.purple)
                        }
                        .buttonStyle(.plain)
                        .help("AI 拆解此节点为子架构")
                    }

                    Button {
                        withAnimation(.snappy) { store.isInspectorVisible.toggle() }
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12))
                            .foregroundStyle(store.isInspectorVisible ? Color.accentColor : Color.primary)
                    }
                    .buttonStyle(.plain)
                    .help("展开/收起完整属性面板")

                    Button { store.deleteSelectedElements() } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundStyle(Color.red.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("删除 (⌫)")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func quickColorPopover(colors: [CanvasColor], current: CanvasColor, onSelect: @escaping (CanvasColor) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(24), spacing: 6), count: 6), spacing: 6) {
            ForEach(colors, id: \.hex) { col in
                Button {
                    onSelect(col)
                } label: {
                    let c = col.rgba
                    ZStack {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(col.isClear ? Color.clear : Color(red: c.r, green: c.g, blue: c.b))
                            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.8))
                        if col.isClear {
                            Rectangle()
                                .fill(Color.red.opacity(0.75))
                                .frame(width: 18, height: 1.5)
                                .rotationEffect(.degrees(-45))
                        }
                    }
                    .frame(width: 24, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(current == col ? Color.accentColor : Color.clear, lineWidth: 2)
                            .padding(-2)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(10)
    }
}
