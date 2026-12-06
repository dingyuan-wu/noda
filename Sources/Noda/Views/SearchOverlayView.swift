import NodaCore
import SwiftUI

struct SearchOverlayView: View {
    @Bindable var store: BoardStore
    @FocusState private var isFocused: Bool
    @State private var selectedHitIndex: Int = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Search input row
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜节点、导图、表格、备注（支持拼音、#标签、@角色）", text: $store.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isFocused)
                    .onSubmit {
                        jumpToSelectedHitOrNext()
                    }

                if !store.searchQuery.isEmpty {
                    Text("\(store.searchMatches.isEmpty ? 0 : store.activeSearchIndex + 1)/\(store.searchMatches.count)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Button { store.focusPreviousSearchMatch() } label: {
                        Image(systemName: "chevron.up")
                    }
                    .buttonStyle(.plain)
                    .disabled(store.searchMatches.isEmpty)
                    .help("当前页上一个匹配")

                    Button { store.focusNextSearchMatch() } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.plain)
                    .disabled(store.searchMatches.isEmpty)
                    .help("当前页下一个匹配")
                }

                Button {
                    closeSearch()
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .help("关闭搜索 (Esc)")
            }

            // Category filter pills
            HStack(spacing: 4) {
                ForEach(SearchResultCategory.allCases) { cat in
                    let active = store.searchCategoryFilter == cat
                    Button {
                        store.searchCategoryFilter = cat
                        selectedHitIndex = 0
                    } label: {
                        Text(cat.chineseName)
                            .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(active ? Color.accentColor : Color.primary.opacity(0.06))
                            )
                            .foregroundStyle(active ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("\(store.searchIndex.indexedBoardCount) 画板已索引")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            if store.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text("提示：支持全拼/首字母（如 swdt 搜思维导图）、空格多词、#标签、@角色")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            } else if store.searchHits.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.tertiary)
                    Text("未找到匹配内容")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text("本地全部匹配 (\(store.searchHits.count))")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("↑↓ 选择 · ↵ 跳转")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 4)
                            .padding(.bottom, 2)

                            ForEach(Array(store.searchHits.prefix(15).enumerated()), id: \.element.id) { idx, hit in
                                let isRowSelected = idx == selectedHitIndex
                                Button {
                                    openHit(hit)
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(hit.badge)
                                            .font(.system(size: 9.5, weight: .semibold))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.accentColor.opacity(0.14), in: Capsule())
                                            .foregroundStyle(Color.accentColor)
                                            .frame(minWidth: 38)

                                        VStack(alignment: .leading, spacing: 1.5) {
                                            Text(highlightedText(hit.snippet, terms: hit.matchedTerms))
                                                .font(.system(size: 12))
                                                .lineLimit(1)

                                            HStack(spacing: 4) {
                                                Text(hit.boardTitle)
                                                if !hit.folderPath.isEmpty {
                                                    Text("· \(hit.folderPath)")
                                                }
                                                if let pageName = hit.pageName {
                                                    Text("· \(pageName)")
                                                }
                                            }
                                            .font(.system(size: 10))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                        }
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.vertical, 5)
                                    .padding(.horizontal, 7)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(isRowSelected ? Color.accentColor.opacity(0.14) : Color.clear)
                                    )
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(idx)
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                    .onChange(of: selectedHitIndex) { _, newIdx in
                        withAnimation(.snappy) {
                            proxy.scrollTo(newIdx, anchor: .center)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(width: 400)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onKeyPress(.downArrow) {
            guard !store.searchHits.isEmpty else { return .ignored }
            let cap = min(store.searchHits.count, 15)
            selectedHitIndex = (selectedHitIndex + 1) % cap
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !store.searchHits.isEmpty else { return .ignored }
            let cap = min(store.searchHits.count, 15)
            selectedHitIndex = (selectedHitIndex - 1 + cap) % cap
            return .handled
        }
        .onKeyPress(.escape) {
            closeSearch()
            return .handled
        }
        .onChange(of: store.searchQuery) { _, _ in
            selectedHitIndex = 0
        }
        .onAppear {
            isFocused = true
        }
    }

    private func closeSearch() {
        store.searchQuery = ""
        store.searchCategoryFilter = .all
        store.isSearchVisible = false
    }

    private func jumpToSelectedHitOrNext() {
        let cap = min(store.searchHits.count, 15)
        if cap > 0, selectedHitIndex < cap {
            openHit(store.searchHits[selectedHitIndex])
        } else {
            store.focusNextSearchMatch()
        }
    }

    private func openHit(_ hit: SearchHit) {
        if store.currentFileURL?.standardizedFileURL == hit.boardURL.standardizedFileURL {
            if let pID = hit.pageID { store.selectPage(pID) }
            if let elID = hit.elementID { store.centerOn(elementID: elID) }
        } else {
            store.openBoard(at: hit.boardURL, pageID: hit.pageID, focusElementID: hit.elementID)
        }
    }

    private func highlightedText(_ source: String, terms: [String]) -> AttributedString {
        var attr = AttributedString(source)
        for term in terms where !term.isEmpty {
            var searchStart = attr.startIndex
            while searchStart < attr.endIndex,
                  let range = attr[searchStart..<attr.endIndex].range(of: term, options: [.caseInsensitive]) {
                attr[range].foregroundColor = .accentColor
                attr[range].font = .system(size: 12, weight: .semibold)
                searchStart = range.upperBound
            }
        }
        return attr
    }
}
