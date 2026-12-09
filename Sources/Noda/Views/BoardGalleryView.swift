import AppKit
import NodaCore
import SwiftUI

struct BoardGalleryView: View {
    @Bindable var store: BoardStore

    private enum SortOption: String, CaseIterable, Identifiable {
        case updated = "最近修改"
        case title = "名称"
        case elements = "元素数量"
        var id: String { rawValue }
    }

    @State private var searchText: String = ""
    @FocusState private var isSearchFocused: Bool
    @State private var sortOption: SortOption = .updated
    @State private var isCreatingFolder = false
    @State private var newFolderParentPath: String = ""
    @State private var newFolderName: String = ""
    @State private var renamingFolder: BoardFolder?
    @State private var renameFolderDraft: String = ""
    @Namespace private var galleryGlassNS

    private var allFlatFolders: [BoardFolder] {
        store.workspace.flatFolders()
    }

    private var contentMatchesByBoard: [URL: SearchHit] {
        store.gallerySearchMatches(for: searchText)
    }

    private var visibleBoards: [BoardSummary] {
        var list = store.boards
        if store.showPinnedOnly {
            list = list.filter(\.isPinned)
        } else if let folder = store.selectedFolderFilter {
            if folder.isEmpty {
                list = list.filter { $0.folderPath.isEmpty }
            } else {
                list = list.filter { $0.folderPath == folder || $0.folderPath.hasPrefix("\(folder)/") }
            }
        }

        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !q.isEmpty {
            let matches = contentMatchesByBoard
            let lower = q.lowercased()
            list = list.filter { summary in
                summary.title.lowercased().contains(lower)
                    || summary.folderPath.lowercased().contains(lower)
                    || matches[summary.url.standardizedFileURL] != nil
            }
            // When searching, rank by relevance score first!
            return list.sorted { a, b in
                let sa = matches[a.url.standardizedFileURL]?.score ?? 0
                let sb = matches[b.url.standardizedFileURL]?.score ?? 0
                if sa != sb { return sa > sb }
                return a.updatedAt > b.updatedAt
            }
        }

        switch sortOption {
        case .updated:
            return list.sorted {
                if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
                return $0.updatedAt > $1.updatedAt
            }
        case .title:
            return list.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .elements:
            return list.sorted { $0.elementCount > $1.elementCount }
        }
    }

    private var headerTitle: String {
        if store.showPinnedOnly { return "已置顶画板" }
        guard let folder = store.selectedFolderFilter else { return "全部画板" }
        return folder.isEmpty ? "未分组画板" : folder
    }

    var body: some View {
        NavigationSplitView {
            // Native macOS 26 Floating Liquid Glass Sidebar
            List {
                Section("画板库") {
                    smartRow(
                        title: "全部画板",
                        icon: "square.grid.2x2",
                        count: store.boards.count,
                        selected: !store.showPinnedOnly && store.selectedFolderFilter == nil
                    ) {
                        store.showPinnedOnly = false
                        store.selectedFolderFilter = nil
                    }

                    smartRow(
                        title: "已置顶",
                        icon: "pin.fill",
                        count: store.boards.filter(\.isPinned).count,
                        selected: store.showPinnedOnly
                    ) {
                        store.showPinnedOnly = true
                        store.selectedFolderFilter = nil
                    }

                    smartRow(
                        title: "未分组",
                        icon: "tray",
                        count: store.boards.filter { $0.folderPath.isEmpty }.count,
                        selected: !store.showPinnedOnly && store.selectedFolderFilter == ""
                    ) {
                        store.showPinnedOnly = false
                        store.selectedFolderFilter = ""
                    }
                }

                Section {
                    if store.folders.isEmpty {
                        Text("点击右侧按钮新建文件夹来分类整理画板")
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(store.folders) { folder in
                            folderTreeRow(folder, depth: 0)
                        }
                    }
                } header: {
                    HStack {
                        Text("文件夹")
                        Spacer()
                        Button {
                            newFolderParentPath = ""
                            newFolderName = ""
                            isCreatingFolder = true
                        } label: {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 12))
                        }
                        .buttonStyle(.plain)
                        .padding(.trailing, 6)
                        .help("新建文件夹")
                    }
                }
            }
            .listStyle(.sidebar)
            .safeAreaInset(edge: .top, spacing: 0) {
                HStack {
                    Text("诺达画板")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 26)
                .padding(.bottom, 6)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                HStack {
                    Button {
                        NSWorkspace.shared.open(store.workspace.rootURL)
                    } label: {
                        Label("打开本地文件夹", systemImage: "folder")
                            .font(.system(size: 11.5))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    Spacer()
                    Text("\(store.boards.count) 个画板")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .navigationSplitViewColumnWidth(min: 220, ideal: 248, max: 300)
        } detail: {
            // Right: Edge-to-Edge Gallery Grid scrolling cleanly beneath Floating Liquid Glass Header
            Group {
                if visibleBoards.isEmpty {
                    ContentUnavailableView {
                        Label("此分类下暂无画板", systemImage: "rectangle.on.rectangle.angled")
                    } description: {
                        Text("点击「新建画板」开始创作，或导入本地 `.noda` / `.excalidraw` 文件。")
                    } actions: {
                        Button("新建画板") {
                            store.createNewBoard(
                                title: "画板 \(store.boards.count + 1)",
                                inFolder: store.selectedFolderFilter ?? ""
                            )
                        }
                        .buttonStyle(.glassProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 224, maximum: 280), spacing: 18)],
                            spacing: 18
                        ) {
                            ForEach(visibleBoards) { summary in
                                GalleryBoardCard(
                                    summary: summary,
                                    matchedHit: contentMatchesByBoard[summary.url.standardizedFileURL],
                                    isCurrent: store.currentFileURL?.standardizedFileURL == summary.url.standardizedFileURL,
                                    allFolders: allFlatFolders,
                                    store: store
                                )
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 10)
                        .padding(.bottom, 28)
                    }
                }
            }
            .background(Color(nsColor: .windowBackgroundColor))
            .safeAreaInset(edge: .top, spacing: 0) {
                galleryFloatingHeader
            }
        }
        .navigationSplitViewStyle(.balanced)
        .alert("新建文件夹", isPresented: $isCreatingFolder) {
            TextField("例如：系统架构 / 产品方案", text: $newFolderName)
            Button("取消", role: .cancel) {}
            Button("创建") {
                let clean = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    store.createFolder(name: clean, parentPath: newFolderParentPath)
                }
            }
        } message: {
            Text(newFolderParentPath.isEmpty ? "将在 ~/Documents/Noda 下创建真实本地文件夹" : "将在「\(newFolderParentPath)」下创建子文件夹")
        }
        .alert("重命名文件夹", isPresented: Binding(
            get: { renamingFolder != nil },
            set: { if !$0 { renamingFolder = nil } }
        )) {
            TextField("新名称", text: $renameFolderDraft)
            Button("取消", role: .cancel) { renamingFolder = nil }
            Button("确定") {
                if let folder = renamingFolder {
                    store.renameFolder(folder, to: renameFolderDraft)
                }
                renamingFolder = nil
            }
        }
        .onAppear {
            store.refreshBoards()
        }
        .onChange(of: store.galleryFocusSearchToken) { _, _ in
            isSearchFocused = true
        }
    }

    private var galleryFloatingHeader: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation(.snappy) {
                        store.isGalleryVisible = false
                    }
                } label: {
                    Label("返回画布", systemImage: "chevron.left")
                        .font(.system(size: 12.5, weight: .medium))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("gallery-back", in: galleryGlassNS)

                Text(headerTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .lineLimit(1)
                    .padding(.leading, 4)

                Spacer(minLength: 8)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField("全文搜索画板、节点、导图、表格（支持拼音）…", text: $searchText)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .focused($isSearchFocused)
                        .frame(width: 232)
                    if !searchText.isEmpty {
                        Button { searchText = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("gallery-search", in: galleryGlassNS)

                HStack(spacing: 8) {
                    Picker("排序", selection: $sortOption) {
                        ForEach(SortOption.allCases) { opt in
                            Text(opt.rawValue).tag(opt)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 96)

                    Divider().frame(height: 14)

                    Button {
                        FileIOHelper.openBoard(into: store)
                    } label: {
                        Label("导入", systemImage: "square.and.arrow.down")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .help("打开或导入 .noda / .excalidraw")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .glassEffect(.regular.interactive(), in: .capsule)
                .glassEffectID("gallery-tools", in: galleryGlassNS)

                Button {
                    store.createNewBoard(
                        title: "画板 \(store.boards.count + 1)",
                        inFolder: store.selectedFolderFilter ?? ""
                    )
                } label: {
                    Label("新建画板", systemImage: "plus")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.accentColor).interactive(), in: .capsule)
                .glassEffectID("gallery-new", in: galleryGlassNS)
            }
            .padding(.horizontal, 22)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
    }

    private func smartRow(title: String, icon: String, count: Int, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 12.5))
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .frame(width: 18)
                Text(title)
                    .font(.system(size: 13, weight: selected ? .semibold : .regular))
                Spacer()
                Text("\(count)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.14) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
    }

    private func folderTreeRow(_ folder: BoardFolder, depth: Int) -> AnyView {
        let isSelected = !store.showPinnedOnly && store.selectedFolderFilter == folder.relativePath
        return AnyView(
            VStack(alignment: .leading, spacing: 2) {
                Button {
                    store.showPinnedOnly = false
                    store.selectedFolderFilter = folder.relativePath
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: isSelected ? "folder.fill" : "folder")
                            .font(.system(size: 12.5))
                            .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                            .frame(width: 18)
                        Text(folder.name)
                            .font(.system(size: 13, weight: isSelected ? .semibold : .regular))
                            .lineLimit(1)
                        Spacer()
                        Text("\(folder.boardCount)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.leading, CGFloat(10 + depth * 14))
                    .padding(.trailing, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button("在此文件夹新建画板") {
                        store.createNewBoard(title: "未命名画板", inFolder: folder.relativePath)
                    }
                    Button("新建子文件夹…") {
                        newFolderParentPath = folder.relativePath
                        newFolderName = ""
                        isCreatingFolder = true
                    }
                    Button("重命名…") {
                        renameFolderDraft = folder.name
                        renamingFolder = folder
                    }
                    Button("在 Finder 中显示") {
                        NSWorkspace.shared.activateFileViewerSelecting([folder.url])
                    }
                    Divider()
                    Button("删除文件夹", role: .destructive) {
                        store.deleteFolder(folder)
                    }
                }

                ForEach(folder.children) { child in
                    folderTreeRow(child, depth: depth + 1)
                }
            }
            .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 6))
        )
    }
}

private struct GalleryBoardCard: View {
    let summary: BoardSummary
    let matchedHit: SearchHit?
    let isCurrent: Bool
    let allFolders: [BoardFolder]
    @Bindable var store: BoardStore

    @State private var thumbnail: NSImage?
    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Live-rendered thumbnail preview
            ZStack(alignment: .topTrailing) {
                let bgColor = themeBGColor(summary.themePreset)
                Rectangle()
                    .fill(bgColor)
                    .overlay {
                        if let thumbnail {
                            Image(nsImage: thumbnail)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding(8)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                    .frame(height: 146)
                    .clipped()

                HStack(spacing: 4) {
                    if summary.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.white)
                            .padding(5)
                            .background(Color.accentColor, in: Circle())
                    }
                    if isCurrent {
                        Text("当前")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor, in: Capsule())
                    }
                }
                .padding(8)
            }

            Divider()

            VStack(alignment: .leading, spacing: 4) {
                Text(summary.title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .lineLimit(1)

                if let hit = matchedHit, hit.elementID != nil {
                    HStack(spacing: 4) {
                        Text(hit.badge)
                            .font(.system(size: 9, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.accentColor.opacity(0.15), in: Capsule())
                            .foregroundStyle(Color.accentColor)
                        Text(hit.snippet)
                            .font(.system(size: 11))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 6) {
                    if !summary.folderPath.isEmpty {
                        Label(summary.folderPath, systemImage: "folder")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    } else {
                        Text("\(summary.pageCount) 页 · \(summary.elementCount) 元素")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Text(summary.updatedAt, style: .relative)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(11)
            .background(Color(nsColor: .controlBackgroundColor))
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    isCurrent || isHovering ? Color.accentColor : Color.primary.opacity(0.10),
                    lineWidth: isCurrent || isHovering ? 1.6 : 1
                )
        )
        .shadow(color: .black.opacity(isHovering ? 0.12 : 0.05), radius: isHovering ? 10 : 4, y: 2)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture {
            if let hit = matchedHit, hit.elementID != nil {
                store.openBoard(at: summary.url, pageID: hit.pageID, focusElementID: hit.elementID)
            } else {
                store.openBoard(at: summary.url)
            }
        }
        .contextMenu {
            Button("打开画板") {
                store.openBoard(at: summary.url)
            }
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
                if !allFolders.isEmpty {
                    Divider()
                    ForEach(allFolders) { folder in
                        Button(folder.relativePath) {
                            store.moveBoard(summary, toFolder: folder.relativePath)
                        }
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
        .task(id: summary.updatedAt) {
            let ws = store.workspace
            let s = summary
            let data = await Task.detached(priority: .utility) {
                ws.thumbnailPNGData(for: s)
            }.value
            if let data, let img = NSImage(data: data) {
                thumbnail = img
            }
        }
    }

    private func themeBGColor(_ preset: CanvasThemePreset) -> Color {
        if let bg = preset.backgroundColor?.rgba {
            return Color(red: bg.r, green: bg.g, blue: bg.b)
        }
        return Color(nsColor: .textBackgroundColor)
    }
}
