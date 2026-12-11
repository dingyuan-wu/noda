import AppKit
import NodaCore
import SwiftUI

struct InspectorPanelView: View {
    @Bindable var store: BoardStore
    @State private var tagsDraft: String = ""
    @State private var notesDraft: String = ""
    @State private var linkDraft: String = ""
    @State private var textContentDraft: String = ""

    private var activeElement: CanvasElement? {
        store.selectedElements.first
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if let active = activeElement {
                    elementInspector(active)
                    Divider().opacity(0.5)
                    canvasThemeSection(collapsedHeader: true)
                } else {
                    canvasThemeSection(collapsedHeader: false)
                    Divider().opacity(0.5)
                    defaultToolStyleSection
                }
            }
            .padding(14)
        }
        .frame(width: 256)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onChange(of: store.selectedIDs) { _, _ in
            syncDraftFields()
        }
        .onAppear {
            syncDraftFields()
        }
    }

    private func syncDraftFields() {
        let first = store.selectedElements.first
        tagsDraft = first?.tags.joined(separator: ", ") ?? ""
        notesDraft = first?.notes ?? ""
        linkDraft = first?.linkURL ?? ""
        textContentDraft = first?.text ?? ""
    }

    // MARK: - Canvas Background & Theme Studio

    private func canvasThemeSection(collapsedHeader: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("画布背景与主题", systemImage: "paintpalette")
                    .font(.system(size: 12.5, weight: .semibold))
                Spacer()
                Text(store.document.themePreset.chineseName)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            // Theme preset swatch cards
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                ForEach(CanvasThemePreset.allCases.filter { $0 != .custom }) { preset in
                    let isSelected = store.document.themePreset == preset
                    Button {
                        store.setThemePreset(preset)
                    } label: {
                        VStack(spacing: 3) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(themePreviewColor(preset))
                                    .frame(height: 24)
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .strokeBorder(
                                                isSelected ? Color.accentColor : Color.primary.opacity(0.18),
                                                lineWidth: isSelected ? 2 : 0.8
                                            )
                                    )
                                if preset == .adaptive {
                                    Image(systemName: "circle.lefthalf.filled")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                } else if preset == .blueprint {
                                    Image(systemName: "grid")
                                        .font(.system(size: 10))
                                        .foregroundStyle(Color.cyan.opacity(0.8))
                                }
                            }
                            Text(preset.chineseName)
                                .font(.system(size: 9.5, weight: isSelected ? .semibold : .regular))
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }

                // Custom color picker slot
                VStack(spacing: 3) {
                    ColorPicker(
                        "",
                        selection: Binding(
                            get: {
                                let c = store.document.customBackgroundColor.rgba
                                return Color(red: c.r, green: c.g, blue: c.b)
                            },
                            set: { newColor in
                                if let ns = NSColor(newColor).usingColorSpace(.sRGB) {
                                    store.document.customBackgroundColor = CanvasColor(
                                        r: Double(ns.redComponent),
                                        g: Double(ns.greenComponent),
                                        b: Double(ns.blueComponent)
                                    )
                                    store.document.themePreset = .custom
                                    store.bumpRevision()
                                    store.saveCurrentBoard(silent: true)
                                }
                            }
                        ),
                        supportsOpacity: false
                    )
                    .labelsHidden()
                    .frame(height: 24)
                    Text("自定义")
                        .font(.system(size: 9.5, weight: store.document.themePreset == .custom ? .semibold : .regular))
                }
            }

            // Background pattern picker (5 patterns)
            sectionLabel("底纹图案")
            HStack(spacing: 4) {
                ForEach(CanvasBackground.allCases) { pattern in
                    let active = store.document.background == pattern
                    Button {
                        store.document.background = pattern
                        store.bumpRevision()
                        store.saveCurrentBoard(silent: true)
                    } label: {
                        Text(pattern.chineseName)
                            .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(active ? Color.white : Color.primary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if store.document.background != .plain {
                HStack {
                    Text("网格浓度")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { store.document.gridOpacity },
                            set: {
                                store.document.gridOpacity = $0
                                store.bumpRevision()
                            }
                        ),
                        in: 0.05...0.55,
                        step: 0.02
                    )
                    Text("\(Int(store.document.gridOpacity * 100))%")
                        .font(.caption.monospacedDigit())
                        .frame(width: 32, alignment: .trailing)
                }

                HStack {
                    Text("网格间距")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Picker("", selection: Binding(
                        get: { Int(store.document.gridSize) },
                        set: {
                            store.document.gridSize = Double($0)
                            store.bumpRevision()
                        }
                    )) {
                        Text("16").tag(16)
                        Text("24").tag(24)
                        Text("32").tag(32)
                        Text("48").tag(48)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 148)
                }
            }

            HStack {
                Toggle("网格吸附", isOn: Binding(
                    get: { store.document.snapToGrid },
                    set: { store.document.snapToGrid = $0 }
                ))
                .font(.caption)

                Spacer()

                Toggle("小地图", isOn: $store.showMinimap)
                    .font(.caption)
            }

            if !collapsedHeader {
                Button {
                    store.autoLayoutCurrentPage()
                } label: {
                    Label("一键整齐自动排版", systemImage: "rectangle.3.group")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Selected Element Inspector

    private func elementInspector(_ active: CanvasElement) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Text(active.kind.chineseName)
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                if active.isLocked {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                Text("\(store.selectedIDs.count) 选中")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Dedicated Mind Map Controls
            if active.kind == .mindMapNode {
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("思维导图结构")
                    HStack(spacing: 6) {
                        Button {
                            _ = store.addMindMapChild(to: active.id)
                        } label: {
                            Label("子节点", systemImage: "plus")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .help("快捷键 Tab")

                        Button {
                            _ = store.addMindMapSibling(of: active.id)
                        } label: {
                            Label("同级", systemImage: "arrow.turn.down.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("快捷键 ⌘↩")
                    }

                    sectionLabel("导图布局")
                    Picker("", selection: Binding(
                        get: { active.mindMapLayout ?? .balanced },
                        set: { store.setMindMapLayout($0, for: active.id) }
                    )) {
                        ForEach(MindMapLayoutStyle.allCases) { style in
                            Text(style.chineseName).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    HStack(spacing: 6) {
                        Button(active.isMindMapCollapsed ? "展开分支" : "收起分支") {
                            store.toggleMindMapCollapse(nodeID: active.id)
                        }
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)

                        Button("复制大纲") {
                            store.exportMindMapMarkdown(containing: active.id)
                        }
                        .controlSize(.small)
                        .frame(maxWidth: .infinity)
                    }
                }
                .padding(9)
                .background(Color.indigo.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Dedicated Table Controls
            if active.kind == .table {
                let table = active.tableData ?? TableData()
                VStack(alignment: .leading, spacing: 8) {
                    sectionLabel("表格行列（双击单元格编辑，Tab 下一格）")
                    HStack {
                        Text("行：\(table.rowCount)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        Spacer()
                        Button { store.removeTableRow(elementID: active.id) } label: { Image(systemName: "minus") }
                            .controlSize(.small)
                            .disabled(table.rowCount <= 1)
                        Button { store.addTableRow(elementID: active.id) } label: { Image(systemName: "plus") }
                            .controlSize(.small)
                    }
                    HStack {
                        Text("列：\(table.colCount)")
                            .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                        Spacer()
                        Button { store.removeTableColumn(elementID: active.id) } label: { Image(systemName: "minus") }
                            .controlSize(.small)
                            .disabled(table.colCount <= 1)
                        Button { store.addTableColumn(elementID: active.id) } label: { Image(systemName: "plus") }
                            .controlSize(.small)
                    }

                    Toggle("表头行高亮", isOn: Binding(
                        get: { table.hasHeaderRow },
                        set: { v in
                            store.updateElement(id: active.id, recordUndo: true) { $0.tableData?.hasHeaderRow = v }
                        }
                    ))
                    .font(.caption)

                    Toggle("首列高亮", isOn: Binding(
                        get: { table.hasHeaderColumn },
                        set: { v in
                            store.updateElement(id: active.id, recordUndo: true) { $0.tableData?.hasHeaderColumn = v }
                        }
                    ))
                    .font(.caption)

                    Toggle("隔行斑马纹", isOn: Binding(
                        get: { table.stripedRows },
                        set: { v in
                            store.updateElement(id: active.id, recordUndo: true) { $0.tableData?.stripedRows = v }
                        }
                    ))
                    .font(.caption)

                    sectionLabel("表头配色")
                    colorGrid(colors: CanvasColor.fillPalette.filter { !$0.isClear }, current: table.headerColor) { color in
                        store.updateElement(id: active.id, recordUndo: true) { $0.tableData?.headerColor = color }
                    }

                    Button {
                        store.exportTableMarkdown(elementID: active.id)
                    } label: {
                        Label("复制为 Markdown 表格", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(9)
                .background(Color.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            // Stroke & Fill colors
            if active.kind != .image {
                sectionLabel("描边颜色")
                colorGrid(colors: CanvasColor.strokePalette, current: active.strokeColor) { color in
                    store.defaultStrokeColor = color
                    store.updateSelectedElements { $0.strokeColor = color }
                }

                if active.kind.isClosedShape {
                    sectionLabel("填充颜色")
                    colorGrid(colors: CanvasColor.fillPalette, current: active.fillColor) { color in
                        store.defaultFillColor = color
                        store.updateSelectedElements { $0.fillColor = color }
                    }

                    sectionLabel("填充质感")
                    Picker("", selection: Binding(
                        get: { active.fillStyle },
                        set: { style in
                            store.defaultFillStyle = style
                            store.updateSelectedElements { $0.fillStyle = style }
                        }
                    )) {
                        Text("斜线").tag(NodaCore.FillStyle.hachure)
                        Text("网格").tag(NodaCore.FillStyle.crossHatch)
                        Text("实心").tag(NodaCore.FillStyle.solid)
                        Text("无").tag(NodaCore.FillStyle.none)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                sectionLabel("线条样式")
                Picker("", selection: Binding(
                    get: { active.strokeStyle },
                    set: { style in
                        store.defaultStrokeStyle = style
                        store.updateSelectedElements { $0.strokeStyle = style }
                    }
                )) {
                    Text("实线").tag(StrokeStyleKind.solid)
                    Text("虚线").tag(StrokeStyleKind.dashed)
                    Text("点线").tag(StrokeStyleKind.dotted)
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                HStack {
                    Text("粗细")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { active.strokeWidth },
                            set: { v in
                                store.defaultStrokeWidth = v
                                store.updateSelectedElements(recordUndo: false) { $0.strokeWidth = v }
                            }
                        ),
                        in: 1...8,
                        step: 0.5
                    )
                    Text(String(format: "%.1f", active.strokeWidth))
                        .font(.caption.monospacedDigit())
                        .frame(width: 26, alignment: .trailing)
                }

                HStack {
                    Text("手绘度")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { active.roughness },
                            set: { v in
                                store.defaultRoughness = v
                                store.updateSelectedElements(recordUndo: false) { $0.roughness = v }
                            }
                        ),
                        in: 0...2.2,
                        step: 0.1
                    )
                    Text(String(format: "%.1f", active.roughness))
                        .font(.caption.monospacedDigit())
                        .frame(width: 26, alignment: .trailing)
                }

                if active.kind.isConnector {
                    sectionLabel("连线路由")
                    Picker("", selection: Binding(
                        get: { active.routing },
                        set: { r in
                            store.defaultRouting = r
                            store.updateSelectedElements { $0.routing = r }
                        }
                    )) {
                        Text("曲线").tag(ConnectorRouting.curved)
                        Text("正交").tag(ConnectorRouting.orthogonal)
                        Text("直线").tag(ConnectorRouting.straight)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    sectionLabel("终点箭头")
                    Picker("", selection: Binding(
                        get: { active.endArrowHead },
                        set: { style in
                            store.updateSelectedElements { $0.endArrowHead = style }
                        }
                    )) {
                        Text("无").tag(ArrowHeadStyle.none)
                        Text("箭头").tag(ArrowHeadStyle.openArrow)
                        Text("三角").tag(ArrowHeadStyle.filledTriangle)
                        Text("圆点").tag(ArrowHeadStyle.dot)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }

                // Direct Text Box Editor in Inspector (for users who prefer a dedicated side text box!)
                if store.selectedIDs.count == 1 && active.kind != .table && active.kind != .freehand {
                    sectionLabel("文字内容（实时同步到画布）")
                    TextEditor(text: $textContentDraft)
                        .font(.system(size: 12.5))
                        .frame(height: 54)
                        .padding(4)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                        .onChange(of: textContentDraft) { _, newVal in
                            if active.text != newVal {
                                store.updateElement(id: active.id, recordUndo: false) { $0.text = newVal }
                                if active.kind == .mindMapNode {
                                    store.relayoutMindMap(containing: active.id)
                                }
                            }
                        }
                }

                // Typography
                sectionLabel("字体与排版")
                HStack(spacing: 6) {
                    Picker("", selection: Binding(
                        get: { active.fontFamily },
                        set: { fam in store.updateSelectedElements { $0.fontFamily = fam } }
                    )) {
                        ForEach(TextFontFamily.allCases) { fam in
                            Text(fam.chineseName).tag(fam)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)

                    Button {
                        store.toggleSelectedBold()
                    } label: {
                        Text("B")
                            .font(.system(size: 12, weight: .bold))
                            .frame(width: 24, height: 22)
                            .background(RoundedRectangle(cornerRadius: 5).fill(active.isBold ? Color.accentColor : Color.primary.opacity(0.07)))
                            .foregroundStyle(active.isBold ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                    .help("加粗 (⌘B)")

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
                    .frame(width: 78)
                }

                if active.kind.isClosedShape && active.kind != .frame && active.kind != .table && active.kind != .image {
                    HStack {
                        Text("垂直对齐")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Picker("", selection: Binding(
                            get: { active.textVerticalAlignment },
                            set: { val in store.updateSelectedElements { $0.textVerticalAlignment = val } }
                        )) {
                            Image(systemName: "align.vertical.top")
                                .help("顶部对齐")
                                .tag(TextVerticalAlignment.top)
                            Image(systemName: "align.vertical.center")
                                .help("垂直居中")
                                .tag(TextVerticalAlignment.middle)
                            Image(systemName: "align.vertical.bottom")
                                .help("底部对齐")
                                .tag(TextVerticalAlignment.bottom)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 108)
                    }
                }

                HStack {
                    Text("字号")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { active.fontSize },
                            set: { v in store.setSelectedFontSize(v) }
                        ),
                        in: 10...72,
                        step: 1
                    )
                    Text("\(Int(active.fontSize))")
                        .font(.caption.monospacedDigit())
                        .frame(width: 28, alignment: .trailing)
                }
            }

            HStack {
                Text("透明度")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { active.opacity },
                        set: { v in store.updateSelectedElements(recordUndo: false) { $0.opacity = v } }
                    ),
                    in: 0.15...1.0,
                    step: 0.05
                )
                Text("\(Int(active.opacity * 100))%")
                    .font(.caption.monospacedDigit())
                    .frame(width: 34, alignment: .trailing)
            }

            // Searchable tags, semantic role, rich notes & link (AI-friendly metadata!)
            if store.selectedIDs.count == 1 {
                Divider().opacity(0.4)
                sectionLabel("语义角色（AI / 搜索理解）")
                Picker("", selection: Binding(
                    get: { active.semanticRole ?? .custom },
                    set: { role in
                        store.updateElement(id: active.id, recordUndo: true) { el in
                            el.semanticRole = role
                            if el.kind.isClosedShape && el.kind != .frame && el.kind != .stickyNote && el.kind != .table && el.kind != .mindMapNode {
                                el.iconName = role.defaultIcon
                            }
                        }
                        store.saveCurrentBoard(silent: true)
                    }
                )) {
                    ForEach(SemanticRole.allCases) { r in
                        Text(r.chineseName).tag(r)
                    }
                }
                .labelsHidden()
                .controlSize(.small)

                sectionLabel("节点详细备注（⌘F 可搜，AI 可读）")
                TextEditor(text: $notesDraft)
                    .font(.system(size: 11.5))
                    .frame(height: 58)
                    .padding(4)
                    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7))
                    .onChange(of: notesDraft) { _, newVal in
                        if active.notes != newVal {
                            store.updateElement(id: active.id, recordUndo: false) { $0.notes = newVal }
                        }
                    }

                sectionLabel("关联链接（URL / 文档）")
                HStack(spacing: 4) {
                    TextField("https://...", text: $linkDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11))
                        .onSubmit {
                            let clean = linkDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                            store.updateElement(id: active.id, recordUndo: true) { $0.linkURL = clean.isEmpty ? nil : clean }
                            store.saveCurrentBoard(silent: true)
                        }
                    if let urlStr = active.linkURL, let url = URL(string: urlStr) {
                        Button {
                            NSWorkspace.shared.open(url)
                        } label: {
                            Image(systemName: "arrow.up.right.square")
                        }
                        .controlSize(.small)
                        .help("打开链接")
                    }
                }

                sectionLabel("检索标签（逗号分隔，⌘F 可搜）")
                TextField("如: backend, auth, v2", text: $tagsDraft)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11.5))
                    .onSubmit {
                        let parsed = tagsDraft
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        store.updateElement(id: active.id, recordUndo: true) { $0.tags = parsed }
                        store.saveCurrentBoard(silent: true)
                    }
            }

            // Alignment & Distribution
            if store.selectedIDs.count >= 2 {
                sectionLabel("对齐与分布")
                HStack(spacing: 4) {
                    alignButton(.left, "align.horizontal.left")
                    alignButton(.centerHorizontal, "align.horizontal.center")
                    alignButton(.right, "align.horizontal.right")
                    Spacer()
                    alignButton(.top, "align.vertical.top")
                    alignButton(.centerVertical, "align.vertical.center")
                    alignButton(.bottom, "align.vertical.bottom")
                }
                if store.selectedIDs.count >= 3 {
                    HStack(spacing: 6) {
                        Button("水平等距分布") { store.distributeSelected(.horizontal) }
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                        Button("垂直等距分布") { store.distributeSelected(.vertical) }
                            .controlSize(.small)
                            .frame(maxWidth: .infinity)
                    }
                }
            }

            // Layering, Group, Lock, AI Expand
            sectionLabel("图层与操作")
            HStack(spacing: 5) {
                Button("置顶") { store.bringSelectedToFront() }.controlSize(.small)
                Button("置底") { store.sendSelectedToBack() }.controlSize(.small)
                if store.selectedIDs.count >= 2 {
                    Button("组合") { store.groupSelectedElements() }.controlSize(.small)
                } else if active.groupID != nil {
                    Button("解组") { store.ungroupSelectedElements() }.controlSize(.small)
                }
                Spacer()
                Button {
                    store.toggleLockSelectedElements()
                } label: {
                    Image(systemName: active.isLocked ? "lock.open" : "lock")
                }
                .controlSize(.small)
                .help("锁定/解锁位置")

                Button {
                    store.duplicateSelectedElements()
                } label: {
                    Image(systemName: "plus.square.on.square")
                }
                .controlSize(.small)
                .help("拷贝副本 (⌘D)")

                Button(role: .destructive) {
                    store.deleteSelectedElements()
                } label: {
                    Image(systemName: "trash")
                }
                .controlSize(.small)
                .help("删除")
            }

            if store.selectedIDs.count == 1 && !active.text.isEmpty {
                Button {
                    store.aiExpandSelectedNode()
                } label: {
                    Label(store.isRunningQuickAI ? "AI 拆解中…" : "AI 拆解此节点为子架构", systemImage: "sparkles")
                        .font(.system(size: 11.5, weight: .semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
                .controlSize(.small)
                .disabled(store.isRunningQuickAI)
            }
        }
    }

    // MARK: - Default Style When No Selection

    private var defaultToolStyleSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("新图形默认样式")
                .font(.system(size: 12, weight: .semibold))

            sectionLabel("默认描边")
            colorGrid(colors: CanvasColor.strokePalette, current: store.defaultStrokeColor) { color in
                store.defaultStrokeColor = color
            }

            sectionLabel("默认填充")
            colorGrid(colors: CanvasColor.fillPalette, current: store.defaultFillColor) { color in
                store.defaultFillColor = color
            }
        }
    }

    // MARK: - Helpers

    private func themePreviewColor(_ preset: CanvasThemePreset) -> Color {
        switch preset {
        case .adaptive:
            return Color(nsColor: .windowBackgroundColor)
        default:
            let c = (preset.backgroundColor ?? CanvasColor(hex: "#FFFFFF")).rgba
            return Color(red: c.r, green: c.g, blue: c.b)
        }
    }

    private func sectionLabel(_ title: String) -> some View {
        Text(title)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    private func colorGrid(colors: [CanvasColor], current: CanvasColor, onSelect: @escaping (CanvasColor) -> Void) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
            ForEach(colors, id: \.hex) { color in
                Button {
                    onSelect(color)
                } label: {
                    ZStack {
                        if color.isClear {
                            RoundedRectangle(cornerRadius: 6)
                                .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
                                .overlay(
                                    Path { p in
                                        p.move(to: CGPoint(x: 4, y: 20))
                                        p.addLine(to: CGPoint(x: 20, y: 4))
                                    }.stroke(Color.red.opacity(0.7), lineWidth: 1.5)
                                )
                        } else {
                            let c = color.rgba
                            RoundedRectangle(cornerRadius: 6)
                                .fill(Color(red: c.r, green: c.g, blue: c.b, opacity: c.a))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 6)
                                        .strokeBorder(Color.black.opacity(0.16), lineWidth: 0.8)
                                )
                        }
                    }
                    .frame(width: 24, height: 24)
                    .overlay(
                        RoundedRectangle(cornerRadius: 7)
                            .strokeBorder(current == color ? Color.accentColor : Color.clear, lineWidth: 2)
                            .padding(-2)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func alignButton(_ action: AlignmentAction, _ icon: String) -> some View {
        Button {
            store.alignSelected(action)
        } label: {
            Image(systemName: icon)
                .font(.system(size: 12))
                .frame(width: 28, height: 24)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }
}
