import NodaCore
import SwiftUI

/// Apple Freeform / FigJam-style contextual floating Liquid Glass bar for selected element(s),
/// staying visible even while inline-editing so typography changes apply live!
struct FloatingSelectionBarView: View {
    @Bindable var store: BoardStore
    var glassNamespace: Namespace.ID
    @State private var showStrokePopover = false
    @State private var showFillPopover = false
    @State private var showFontSizePopover = false
    @State private var showTypographyPopover = false

    private var active: CanvasElement? {
        store.selectedElements.first
    }

    private var supportsTypography: Bool {
        guard let active else { return false }
        return active.kind != .image && active.kind != .freehand
    }

    private let fontPresets: [(label: String, size: Double)] = [
        ("极小", 12),
        ("小", 14),
        ("正文", 16),
        ("副标题", 20),
        ("标题", 26),
        ("大标题", 36),
        ("海报", 48),
    ]

    var body: some View {
        if let active {
            HStack(spacing: 6) {
                    // 1. Direct "Edit Text" button (so users never have to guess double-click!)
                    if store.selectedIDs.count == 1 && supportsTypography && active.kind != .table {
                        let isEditing = store.editingElementID == active.id
                        Button {
                            store.requestInlineEdit(for: active.id)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "character.cursor.ibeam")
                                Text(isEditing ? "编辑中" : "编辑文字")
                            }
                            .font(.system(size: 11.5, weight: .medium))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(
                                Capsule().fill(isEditing ? Color.accentColor : Color.primary.opacity(0.08))
                            )
                            .foregroundStyle(isEditing ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                        .help("直接编辑文字（也可双击或按 Enter）")

                        Divider().frame(height: 16)
                    }

                    // 2. Quick Stroke / Text Color Dot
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
                        .help(active.kind == .text ? "文字颜色" : "描边与文字颜色")
                        .popover(isPresented: $showStrokePopover, arrowEdge: .bottom) {
                            quickColorPopover(colors: CanvasColor.strokePalette, current: active.strokeColor) { col in
                                store.defaultStrokeColor = col
                                store.updateSelectedElements { $0.strokeColor = col }
                                showStrokePopover = false
                            }
                        }
                    }

                    // 3. Quick Fill Color Dot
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

                    // 4. Unmistakable Font Size (A- / 16 / A+) + Bold + Font/Align Popover!
                    if supportsTypography {
                        Divider().frame(height: 16)

                        HStack(spacing: 2) {
                            Button {
                                store.adjustSelectedFontSize(by: -2)
                            } label: {
                                Text("A-")
                                    .font(.system(size: 11, weight: .semibold))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help("减小字号 (⇧⌘-)")

                            Button {
                                showFontSizePopover.toggle()
                            } label: {
                                Text("\(Int(active.fontSize.rounded()))")
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                            .help("点击选择字号大小")
                            .popover(isPresented: $showFontSizePopover, arrowEdge: .bottom) {
                                fontSizePopover(currentSize: active.fontSize)
                            }

                            Button {
                                store.adjustSelectedFontSize(by: 2)
                            } label: {
                                Text("A+")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .frame(width: 22, height: 22)
                            }
                            .buttonStyle(.plain)
                            .help("增大字号 (⇧⌘=)")
                        }

                        Button {
                            store.toggleSelectedBold()
                        } label: {
                            Text("B")
                                .font(.system(size: 12.5, weight: .bold))
                                .frame(width: 22, height: 22)
                                .background(
                                    RoundedRectangle(cornerRadius: 6)
                                        .fill(active.isBold ? Color.accentColor : Color.clear)
                                )
                                .foregroundStyle(active.isBold ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                        .help("加粗 (⌘B)")

                        Button {
                            showTypographyPopover.toggle()
                        } label: {
                            Image(systemName: "textformat")
                                .font(.system(size: 12, weight: .medium))
                                .frame(width: 24, height: 22)
                        }
                        .buttonStyle(.plain)
                        .help("字体与对齐方式")
                        .popover(isPresented: $showTypographyPopover, arrowEdge: .bottom) {
                            typographyPopover(active: active)
                        }
                    }

                    // 5. Contextual Mind Map actions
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

                    // 6. Contextual Table actions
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

                    // 7. Contextual Connector routing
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
                        .frame(width: 122)
                    }

                    // 8. Multi-select quick align & group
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

                    // 9. Universal quick actions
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
                                .foregroundStyle(Color.accentColor)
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
                    .help("展开/收起右侧完整属性面板")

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
            .glassEffectID("selection-bar", in: glassNamespace)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private func fontSizePopover(currentSize: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("字号大小")
                    .font(.system(size: 12, weight: .semibold))
                Spacer()
                Text("\(Int(currentSize.rounded())) pt")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.accentColor)
            }

            Slider(
                value: Binding(
                    get: { currentSize },
                    set: { store.setSelectedFontSize($0) }
                ),
                in: 10...72,
                step: 1
            )

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(fontPresets, id: \.size) { preset in
                    let isSelected = abs(currentSize - preset.size) < 0.6
                    Button {
                        store.setSelectedFontSize(preset.size)
                    } label: {
                        VStack(spacing: 1) {
                            Text("\(Int(preset.size))")
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            Text(preset.label)
                                .font(.system(size: 9.5))
                                .foregroundStyle(isSelected ? .white.opacity(0.9) : .secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSelected ? Color.accentColor : Color.primary.opacity(0.06))
                        )
                        .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Text("提示：拖动纯文本框的四角手柄也可直接等比缩放字号")
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(width: 248)
    }

    private func typographyPopover(active: CanvasElement) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("字体风格")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            VStack(spacing: 4) {
                ForEach(TextFontFamily.allCases) { fam in
                    let isSel = active.fontFamily == fam
                    Button {
                        store.defaultFontFamily = fam
                        store.updateSelectedElements { $0.fontFamily = fam }
                    } label: {
                        HStack {
                            Text(fam.chineseName)
                                .font(.system(size: 12.5, weight: isSel ? .semibold : .regular))
                            Spacer()
                            if isSel {
                                Image(systemName: "checkmark")
                                    .font(.caption.bold())
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isSel ? Color.accentColor.opacity(0.14) : Color.clear)
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            Text("水平对齐")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)

            Picker("", selection: Binding(
                get: { active.textAlignment },
                set: { al in store.updateSelectedElements { $0.textAlignment = al } }
            )) {
                Image(systemName: "text.alignleft").tag(TextHorizontalAlignment.left)
                Image(systemName: "text.aligncenter").tag(TextHorizontalAlignment.center)
                Image(systemName: "text.alignright").tag(TextHorizontalAlignment.right)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if active.kind.isClosedShape && active.kind != .frame && active.kind != .table && active.kind != .image {
                Text("垂直对齐")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)

                Picker("", selection: Binding(
                    get: { active.textVerticalAlignment },
                    set: { val in store.updateSelectedElements { $0.textVerticalAlignment = val } }
                )) {
                    Image(systemName: "align.vertical.top").tag(TextVerticalAlignment.top)
                    Image(systemName: "align.vertical.center").tag(TextVerticalAlignment.middle)
                    Image(systemName: "align.vertical.bottom").tag(TextVerticalAlignment.bottom)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
        }
        .padding(12)
        .frame(width: 196)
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
