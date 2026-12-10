import NodaCore
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: BoardStore
    @State private var query: String = ""
    @FocusState private var isFocused: Bool

    private struct CommandItem: Identifiable {
        let id = UUID()
        let title: String
        let subtitle: String
        let icon: String
        let shortcut: String
        let action: () -> Void
    }

    private var commands: [CommandItem] {
        [
            CommandItem(title: "打开画廊与文件夹总览", subtitle: "按文件夹分类浏览所有本地画板的实时缩略图", icon: "square.grid.2x2", shortcut: "⇧⌘O") {
                withAnimation(.snappy) { store.isGalleryVisible.toggle() }
            },
            CommandItem(title: "AI & Skills 架构工作室", subtitle: "组合 Skills、自定义 System Prompt、DeepSeek Flash 生成架构图/思维导图/表格", icon: "sparkles", shortcut: "⇧⌘A") {
                store.isAISheetVisible = true
            },
            CommandItem(title: "插入思维导图", subtitle: "在画布创建交互式思维导图（Tab 添加子节点，⌘↩ 添加同级）", icon: "point.3.connected.trianglepath.dotted", shortcut: "M") {
                _ = store.insertMindMap()
            },
            CommandItem(title: "插入数据表格", subtitle: "创建支持单元格 Tab 跳转与 Markdown 互转的可编辑表格", icon: "tablecells", shortcut: "G") {
                _ = store.insertTable()
            },
            CommandItem(title: "AI 总结当前画布为便签", subtitle: "自动阅读当前图表并生成中文要点便签", icon: "note.text", shortcut: "") {
                store.aiExplainBoardToStickyNote()
            },
            CommandItem(title: "复制画布 AI 语义图谱 JSON", subtitle: "导出 Token 优化的结构化节点/边/表格/备注 JSON，可直接喂给任意 Agent", icon: "curlybraces", shortcut: "") {
                store.copySemanticJSONSnapshot()
            },
            CommandItem(title: "Mermaid 双向工作室", subtitle: "导入 Mermaid 代码或导出当前画布", icon: "chevron.left.forwardslash.chevron.right", shortcut: "⇧⌘M") {
                store.isMermaidSheetVisible = true
            },
            CommandItem(title: "一键整齐自动排版", subtitle: "基于拓扑层级自动重排当前页节点", icon: "rectangle.3.group", shortcut: "⇧⌘L") {
                store.autoLayoutCurrentPage()
            },
            CommandItem(title: "切换为手绘风格 (Sketchy)", subtitle: "Excalidraw 手绘草图质感", icon: "scribble", shortcut: "") {
                store.setRenderStyle(.sketchy)
            },
            CommandItem(title: "切换为精准架构风 (Architectural)", subtitle: "Draw.io 工程级精准矢量与正交连线", icon: "square.on.square.dashed", shortcut: "") {
                store.setRenderStyle(.architectural)
            },
            CommandItem(title: "切换画布主题：工程蓝图", subtitle: "经典深蓝蓝图背景与青色网格", icon: "grid", shortcut: "") {
                store.setThemePreset(.blueprint)
            },
            CommandItem(title: "切换画布主题：暖纸白", subtitle: "柔和温暖的纸张书写质感", icon: "doc.plaintext", shortcut: "") {
                store.setThemePreset(.paper)
            },
            CommandItem(title: "切换画布主题：暗夜深空", subtitle: "低眩光深色画布", icon: "moon.stars", shortcut: "") {
                store.setThemePreset(.midnight)
            },
            CommandItem(title: "复制画布为 2× 高清 PNG", subtitle: "直接粘贴到飞书 / Slack / Notion / GitHub", icon: "photo.on.rectangle", shortcut: "⇧⌘C") {
                store.copyCanvasAsPNG()
            },
            CommandItem(title: "搜索画板与节点", subtitle: "全局搜索当前画布及所有本地 .noda 文件", icon: "magnifyingglass", shortcut: "⌘F") {
                store.isSearchVisible = true
            },
            CommandItem(title: "新建分页", subtitle: "在当前画板内新增一个 Tab 画布页", icon: "plus.rectangle.on.rectangle", shortcut: "⌘T") {
                store.addPage()
            },
            CommandItem(title: "打开组件库（架构 Stencils）", subtitle: "快速插入网关、微服务、数据库、Redis、LLM 等组件", icon: "square.grid.2x2", shortcut: "") {
                store.isSidebarVisible = true
                store.sidebarTab = .shapes
            },
            CommandItem(title: "打开 Skills 侧边栏", subtitle: "一键勾选启用的 AI Diagram Skills", icon: "wand.and.stars", shortcut: "") {
                store.isSidebarVisible = true
                store.sidebarTab = .skills
            },
            CommandItem(title: "缩放以适配全部内容", subtitle: "居中适配当前页所有元素", icon: "viewfinder", shortcut: "⌘1") {
                store.zoomToFit()
            },
            CommandItem(title: "新建本地画板", subtitle: "在 ~/Documents/Noda 创建新画板", icon: "doc.badge.plus", shortcut: "⌘N") {
                store.createNewBoard(title: "画板 \(store.boards.count + 1)")
            },
            CommandItem(title: "打开 / 导入 .excalidraw", subtitle: "兼容打开 .noda 和 .excalidraw 文件", icon: "folder", shortcut: "⌘O") {
                FileIOHelper.openBoard(into: store)
            },
            CommandItem(title: "导出高清 PNG", subtitle: "2× Retina 导出当前画板", icon: "photo", shortcut: "") {
                FileIOHelper.exportPNG(document: store.document, store: store)
            },
            CommandItem(title: "导出矢量 SVG", subtitle: "导出可缩放矢量图", icon: "doc.text.image", shortcut: "") {
                FileIOHelper.exportSVG(document: store.document, store: store)
            },
            CommandItem(title: "导出为 .excalidraw", subtitle: "兼容 Excalidraw 网页与桌面版", icon: "square.and.arrow.up", shortcut: "") {
                FileIOHelper.exportExcalidraw(document: store.document, store: store)
            },
            CommandItem(title: "保存当前画板", subtitle: "写入本地 .noda 文件", icon: "square.and.arrow.down", shortcut: "⌘S") {
                store.saveCurrentBoard()
            },
            CommandItem(title: "打开诺达画板使用手册", subtitle: "在浏览器查阅完整图文说明与快捷键速查", icon: "book", shortcut: "⌘?") {
                if let url = URL(string: "https://woodui.com/noda/docs/") {
                    NSWorkspace.shared.open(url)
                }
            },
        ]
    }

    private var filteredCommands: [CommandItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return commands }
        return commands.filter {
            $0.title.lowercased().contains(q) || $0.subtitle.lowercased().contains(q)
        }
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.24)
                .ignoresSafeArea()
                .onTapGesture { store.isCommandPaletteVisible = false }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: "command")
                        .foregroundStyle(.secondary)
                    TextField("输入命令、主题或 AI 功能…", text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .focused($isFocused)
                        .onSubmit {
                            if let first = filteredCommands.first {
                                store.isCommandPaletteVisible = false
                                first.action()
                            }
                        }
                    Button("ESC") {
                        store.isCommandPaletteVisible = false
                    }
                    .font(.caption.monospaced())
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                .padding(14)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(filteredCommands) { cmd in
                            Button {
                                store.isCommandPaletteVisible = false
                                cmd.action()
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: cmd.icon)
                                        .font(.system(size: 14))
                                        .foregroundStyle(Color.accentColor)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(cmd.title)
                                            .font(.system(size: 13, weight: .medium))
                                        Text(cmd.subtitle)
                                            .font(.system(size: 11))
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if !cmd.shortcut.isEmpty {
                                        Text(cmd.shortcut)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 5))
                                    }
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(6)
                }
                .frame(maxHeight: 380)
            }
            .frame(width: 540)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.26), radius: 28, y: 12)
        }
        .onAppear { isFocused = true }
    }
}
