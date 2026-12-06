import NodaCore
import SwiftUI

struct SearchOverlayView: View {
    @Bindable var store: BoardStore
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField("搜索当前画板节点、标签 & 全部本地画板…", text: $store.searchQuery)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13))
                    .focused($isFocused)
                    .onSubmit {
                        store.focusNextSearchMatch()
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

                    Button { store.focusNextSearchMatch() } label: {
                        Image(systemName: "chevron.down")
                    }
                    .buttonStyle(.plain)
                    .disabled(store.searchMatches.isEmpty)
                }

                Button {
                    store.searchQuery = ""
                    store.isSearchVisible = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }

            if !store.searchQuery.isEmpty && !store.crossBoardHits.isEmpty {
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("本地工作区跨画板匹配 (\(store.crossBoardHits.count))")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)

                        ForEach(store.crossBoardHits.prefix(10)) { hit in
                            Button {
                                if store.currentFileURL == hit.boardURL {
                                    if let pID = hit.pageID { store.selectPage(pID) }
                                    if let elID = hit.elementID { store.centerOn(elementID: elID) }
                                } else {
                                    store.openBoard(at: hit.boardURL, pageID: hit.pageID, focusElementID: hit.elementID)
                                }
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: hit.elementID == nil ? "doc.richtext" : "target")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(hit.snippet)
                                            .font(.system(size: 12))
                                            .lineLimit(1)
                                        HStack(spacing: 4) {
                                            Text(hit.boardTitle)
                                            if let pageName = hit.pageName {
                                                Text("· \(pageName)")
                                            }
                                        }
                                        .font(.system(size: 10.5))
                                        .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                }
                                .padding(.vertical, 3)
                                .padding(.horizontal, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 200)
            }
        }
        .padding(12)
        .frame(width: 350)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onAppear { isFocused = true }
    }
}
