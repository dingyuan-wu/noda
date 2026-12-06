import AppKit
import NodaCore
import SwiftUI
import UniformTypeIdentifiers

struct WorkspaceSidebarView: View {
    @Bindable var store: BoardStore
    @State private var filterText: String = ""
    @State private var isCreatingFolder = false
    @State private var newFolderName = ""

    private var allFlatFolders: [BoardFolder] {
        store.workspace.flatFolders()
    }

    private var filteredBoards: [BoardSummary] {
        var list = store.boards
        if let folder = store.selectedFolderFilter {
            if folder.isEmpty {
                list = list.filter { $0.folderPath.isEmpty }
            } else {
                list = list.filter { $0.folderPath == folder || $0.folderPath.hasPrefix("\(folder)/") }
            }
        }
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return list }
        return list.filter { $0.title.lowercased().contains(q) || $0.folderPath.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top segmented tab switcher
            Picker("", selection: $store.sidebarTab) {
                ForEach(SidebarTab.allCases) { tab in
                    Text(tab.title).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 8)

            Divider().opacity(0.6)

            switch store.sidebarTab {
            case .boards:
                boardsTabContent
            case .shapes:
                shapesTabContent
            case .skills:
                skillsTabContent
            }
        }
        .frame(width: 242)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .alert("新建文件夹", isPresented: $isCreatingFolder) {
            TextField("文件夹名称", text: $newFolderName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let clean = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    store.createFolder(name: clean)
                }
            }
        }
    }

    // MARK: - Tab 1: Local Boards + Folder Filter + Gallery Launcher

    private var boardsTabContent: some View {
        VStack(spacing: 0) {
            // Quick Gallery + New Board + New Folder row
            HStack(spacing: 6) {
                Button {
                    withAnimation(.snappy) {
                        store.isGalleryVisible = true
                    }
                } label: {
                    Label("画廊视图", systemImage: "square.grid.2x2")
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 5)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("打开画廊与文件夹总览 (⇧⌘O)")

                Button {
                    newFolderName = ""
                    isCreatingFolder = true
                } label: {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: 12))
                        .frame(width: 26, height: 26)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("新建文件夹")

                Button {
                    store.createNewBoard(title: "画板 \(store.boards.count + 1)")
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(width: 26, height: 26)
                        .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                }
                .buttonStyle(.plain)
                .help("新建画板 (⌘N)")
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            // Search box
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("过滤画板…", text: $filterText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !filterText.isEmpty {
                    Button { filterText = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 10)
            .padding(.vertical, 8)

            // Compact horizontal folder filter chips when folders exist
            if !allFlatFolders.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        folderChip(title: "全部", selected: store.selectedFolderFilter == nil) {
                            store.selectedFolderFilter = nil
                        }
                        ForEach(allFlatFolders) { f in
                            folderChip(title: f.name, selected: store.selectedFolderFilter == f.relativePath) {
                                store.selectedFolderFilter = f.relativePath
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }
            }

            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(filteredBoards) { summary in
                        let isActive = store.currentFileURL?.standardizedFileURL == summary.url.standardizedFileURL
                        Button {
                            store.openBoard(at: summary.url)
                        } label: {
                            HStack(spacing: 9) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isActive ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.06))
                                        .frame(width: 28, height: 28)
                                    Image(systemName: summary.renderStyle == .sketchy ? "scribble" : "square.on.square.dashed")
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                                }

                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 4) {
                                        if summary.isPinned {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 9))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        Text(summary.title)
                                            .font(.system(size: 12.5, weight: isActive ? .semibold : .medium))
                                            .lineLimit(1)
                                    }
                                    HStack(spacing: 4) {
                                        if !summary.folderPath.isEmpty {
                                            Text(summary.folderPath)
                                            Text("·")
                                        }
                                        Text("\(summary.pageCount)页 · \(summary.elementCount)项")
                                    }
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 6)
                            .padding(.horizontal, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isActive ? Color.accentColor.opacity(0.12) : Color.clear)
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(summary.isPinned ? "取消置顶" : "置顶画板") {
                                store.togglePinBoard(summary)
                            }
                            Button("创建副本") {
                                store.duplicateBoard(summary)
                            }
                            Menu("移动到文件夹") {
                                Button("根目录（未分组）") {
                                    store.moveBoard(summary, toFolder: "")
                                }
                                ForEach(allFlatFolders) { folder in
                                    Button(folder.relativePath) {
                                        store.moveBoard(summary, toFolder: folder.relativePath)
                                    }
                                }
                            }
                            Button("在 Finder 中显示") {
                                NSWorkspace.shared.activateFileViewerSelecting([summary.url])
                            }
                            Divider()
                            Button("删除画板", role: .destructive) {
                                store.deleteBoard(summary)
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }

            Divider().opacity(0.6)

            HStack(spacing: 8) {
                Button {
                    FileIOHelper.openBoard(into: store)
                } label: {
                    Label("打开 / 导入", systemImage: "folder")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .help("打开 .noda 或导入 .excalidraw")

                Spacer()

                Button {
                    NSWorkspace.shared.open(store.workspace.rootURL)
                } label: {
                    Image(systemName: "arrow.up.forward.square")
                        .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .help("在 Finder 打开 ~/Documents/Noda")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
    }

    private func folderChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(selected ? Color.accentColor : Color.primary.opacity(0.07))
                )
                .foregroundStyle(selected ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 2: Architecture & Diagram Shape Library

    private var shapesTabContent: some View {
        let grouped = Dictionary(grouping: ShapeTemplate.library, by: \.category)
        let order = ["架构组件", "数据与中间件", "AI & 工作流", "标注与分组"]

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("点击组件即可插入到画布中心")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 2)

                ForEach(order, id: \.self) { category in
                    if let items = grouped[category] {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(category)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.secondary)

                            LazyVGrid(columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                                ForEach(items) { tpl in
                                    Button {
                                        store.insertTemplate(tpl)
                                    } label: {
                                        VStack(spacing: 5) {
                                            let sc = tpl.strokeColor.rgba
                                            Image(systemName: tpl.iconName)
                                                .font(.system(size: 15, weight: .medium))
                                                .foregroundStyle(Color(red: sc.r, green: sc.g, blue: sc.b))
                                                .frame(height: 20)
                                            Text(tpl.name)
                                                .font(.system(size: 10.5, weight: .medium))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 8)
                                        .padding(.horizontal, 4)
                                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
            }
            .padding(10)
        }
    }

    // MARK: - Tab 3: Diagram Skills Quick Launcher

    private var skillsTabContent: some View {
        VStack(spacing: 0) {
            HStack {
                Text("已启用 \(store.activeSkillIDs.count) 个 Skills")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    store.isAISheetVisible = true
                } label: {
                    Label("管理 / 提示词", systemImage: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.accentColor)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            ScrollView {
                LazyVStack(spacing: 6) {
                    ForEach(store.skills) { skill in
                        let enabled = store.activeSkillIDs.contains(skill.id)
                        HStack(alignment: .top, spacing: 8) {
                            Button {
                                store.toggleSkill(skill.id)
                            } label: {
                                Image(systemName: enabled ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 14))
                                    .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                                    .padding(.top, 2)
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 4) {
                                    Image(systemName: skill.icon)
                                        .font(.system(size: 11))
                                        .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                                    Text(skill.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .lineLimit(1)
                                }
                                Text(skill.summary)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(enabled ? Color.accentColor.opacity(0.11) : Color.primary.opacity(0.04))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(enabled ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1)
                        )
                        .onTapGesture {
                            store.toggleSkill(skill.id)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }

            Divider().opacity(0.6)

            HStack(spacing: 8) {
                Button {
                    importSkillFromDisk()
                } label: {
                    Label("导入 SKILL.md", systemImage: "square.and.arrow.down")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    store.isAISheetVisible = true
                } label: {
                    Label("AI 工作室", systemImage: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
        }
    }

    private func importSkillFromDisk() {
        let panel = NSOpenPanel()
        panel.title = "选择 SKILL.md 或 Markdown 技能文件"
        panel.allowedContentTypes = [.plainText, UTType(filenameExtension: "md") ?? .plainText]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK {
            for url in panel.urls {
                store.importSkillFile(from: url)
            }
        }
    }
}
