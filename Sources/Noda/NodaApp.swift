import AppKit
import CoreSpotlight
import NodaCore
import SwiftUI

final class NodaAppDelegate: NSObject, NSApplicationDelegate {
    @MainActor var pendingOpenURLs: [URL] = []
    @MainActor var onOpenURLs: (([URL]) -> Void)?
    @MainActor var onWillTerminate: (() -> Void)?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func application(_ sender: NSApplication, open urls: [URL]) {
        Task { @MainActor in
            if let handler = onOpenURLs {
                handler(urls)
            } else {
                pendingOpenURLs.append(contentsOf: urls)
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated {
            NotificationCenter.default.post(name: Notification.Name("NodaCommitPendingEdits"), object: nil)
            onWillTerminate?()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct NodaApp: App {
    @NSApplicationDelegateAdaptor(NodaAppDelegate.self) private var appDelegate
    @State private var store = BoardStore()

    private var isEditingTextField: Bool {
        NSApp.keyWindow?.firstResponder is NSTextView || NSApp.keyWindow?.firstResponder is NSText
    }

    var body: some Scene {
        WindowGroup {
            ContentView(store: store)
                .onAppear {
                    appDelegate.onOpenURLs = { urls in
                        openSupportedFiles(urls)
                    }
                    appDelegate.onWillTerminate = {
                        store.saveCurrentBoard(silent: true)
                    }
                    if !appDelegate.pendingOpenURLs.isEmpty {
                        let urls = appDelegate.pendingOpenURLs
                        appDelegate.pendingOpenURLs.removeAll()
                        openSupportedFiles(urls)
                    }
                }
                .onOpenURL { url in
                    openSupportedFiles([url])
                }
                .onContinueUserActivity(CSSearchableItemActionType) { activity in
                    if let url = SpotlightIndexer.boardURL(from: activity) {
                        store.openBoard(at: url)
                    }
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1380, height: 860)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("检查更新…") {
                    checkForUpdatesInteractively()
                }
            }

            CommandGroup(replacing: .newItem) {
                Button("画廊与文件夹总览") {
                    store.isGalleryVisible.toggle()
                }
                .keyboardShortcut("o", modifiers: [.command, .shift])

                Divider()

                Button("新建画板") {
                    store.createNewBoard(title: "画板 \(store.boards.count + 1)")
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("新建分页") {
                    store.addPage()
                }
                .keyboardShortcut("t", modifiers: .command)

                Button("打开 / 导入 .excalidraw…") {
                    FileIOHelper.openBoard(into: store)
                }
                .keyboardShortcut("o", modifiers: .command)

                Divider()

                Button("保存") {
                    store.saveCurrentBoard()
                }
                .keyboardShortcut("s", modifiers: .command)

                Button("另存为 .noda…") {
                    FileIOHelper.saveAs(store: store)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])

                Divider()

                Menu("导出") {
                    Button("高清 PNG (2×)…") {
                        FileIOHelper.exportPNG(document: store.document, store: store)
                    }
                    Button("复制 2× PNG 到剪贴板") {
                        store.copyCanvasAsPNG()
                    }
                    .keyboardShortcut("c", modifiers: [.command, .shift])

                    Button("矢量 SVG…") {
                        FileIOHelper.exportSVG(document: store.document, store: store)
                    }
                    Button("Excalidraw (.excalidraw)…") {
                        FileIOHelper.exportExcalidraw(document: store.document, store: store)
                    }
                }
            }

            CommandGroup(replacing: .undoRedo) {
                Button(store.undoActionName.map { "撤销 \($0)" } ?? "撤销") {
                    if isEditingTextField {
                        NSApp.sendAction(Selector(("undo:")), to: nil, from: nil)
                    } else {
                        store.undo()
                    }
                }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(!isEditingTextField && !store.canUndo)

                Button(store.redoActionName.map { "重做 \($0)" } ?? "重做") {
                    if isEditingTextField {
                        NSApp.sendAction(Selector(("redo:")), to: nil, from: nil)
                    } else {
                        store.redo()
                    }
                }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(!isEditingTextField && !store.canRedo)
            }

            CommandGroup(replacing: .pasteboard) {
                Button("剪切") {
                    if isEditingTextField {
                        NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: nil)
                    } else {
                        store.copySelectedElements()
                        store.deleteSelectedElements()
                    }
                }
                .keyboardShortcut("x", modifiers: .command)

                Button("复制") {
                    if isEditingTextField {
                        NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: nil)
                    } else {
                        store.copySelectedElements()
                    }
                }
                .keyboardShortcut("c", modifiers: .command)

                Button("粘贴") {
                    if isEditingTextField {
                        NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: nil)
                    } else {
                        store.pasteFromClipboard()
                    }
                }
                .keyboardShortcut("v", modifiers: .command)

                Button("拷贝副本") {
                    guard !isEditingTextField else { return }
                    store.duplicateSelectedElements()
                }
                .keyboardShortcut("d", modifiers: .command)
                .disabled(isEditingTextField || store.selectedIDs.isEmpty)

                Button("全选") {
                    if isEditingTextField {
                        NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: nil)
                    } else {
                        store.selectAll()
                    }
                }
                .keyboardShortcut("a", modifiers: .command)

                Divider()

                Button("组合元素") {
                    guard !isEditingTextField else { return }
                    store.groupSelectedElements()
                }
                .keyboardShortcut("g", modifiers: .command)
                .disabled(isEditingTextField || store.selectedIDs.count < 2)

                Button("取消组合") {
                    guard !isEditingTextField else { return }
                    store.ungroupSelectedElements()
                }
                .keyboardShortcut("g", modifiers: [.command, .shift])
                .disabled(isEditingTextField || store.selectedIDs.isEmpty)

                Button("锁定 / 解锁选中元素") {
                    guard !isEditingTextField else { return }
                    store.toggleLockSelectedElements()
                }
                .keyboardShortcut("l", modifiers: .command)
                .disabled(isEditingTextField || store.selectedIDs.isEmpty)

                Divider()

                Button("搜索画板与节点") {
                    if store.isGalleryVisible {
                        store.galleryFocusSearchToken &+= 1
                    } else {
                        withAnimation(.snappy) {
                            store.isSearchVisible = true
                        }
                    }
                }
                .keyboardShortcut("f", modifiers: .command)

                Button("命令面板") {
                    store.isCommandPaletteVisible.toggle()
                }
                .keyboardShortcut("k", modifiers: .command)
            }

            CommandMenu("画布") {
                Button("插入文本框") {
                    store.insertTextBox()
                }
                Button("插入思维导图") {
                    _ = store.insertMindMap()
                }
                Button("插入数据表格") {
                    _ = store.insertTable()
                }
                Divider()
                Button("文字加粗") {
                    store.toggleSelectedBold()
                }
                .keyboardShortcut("b", modifiers: .command)

                Button("增大字号") {
                    store.adjustSelectedFontSize(by: 2)
                }
                .keyboardShortcut("=", modifiers: [.command, .shift])

                Button("减小字号") {
                    store.adjustSelectedFontSize(by: -2)
                }
                .keyboardShortcut("-", modifiers: [.command, .shift])

                Divider()
                Button("切换手绘风格 (Sketchy)") {
                    store.setRenderStyle(.sketchy)
                }
                Button("切换精准架构风 (Architectural)") {
                    store.setRenderStyle(.architectural)
                }
                Divider()
                Menu("画布背景主题") {
                    ForEach(CanvasThemePreset.allCases.filter { $0 != .custom }) { preset in
                        Button(preset.chineseName) {
                            store.setThemePreset(preset)
                        }
                    }
                }
                Menu("底纹图案") {
                    ForEach(CanvasBackground.allCases) { bg in
                        Button(bg.chineseName) {
                            store.document.background = bg
                            store.bumpRevision()
                            store.saveCurrentBoard(silent: true)
                        }
                    }
                }
                Button("一键整齐自动排版") {
                    store.autoLayoutCurrentPage()
                }
                .keyboardShortcut("l", modifiers: [.command, .shift])

                Divider()
                Button("放大") { store.zoom(by: 1.2) }
                    .keyboardShortcut("=", modifiers: .command)
                Button("缩小") { store.zoom(by: 0.82) }
                    .keyboardShortcut("-", modifiers: .command)
                Button("重置缩放 (100%)") { store.resetZoom() }
                    .keyboardShortcut("0", modifiers: .command)
                Button("适配全部内容") { store.zoomToFit() }
                    .keyboardShortcut("1", modifiers: .command)
            }

            CommandMenu("AI & Skills") {
                Button("AI & Skills 架构工作室…") {
                    store.isAISheetVisible = true
                }
                .keyboardShortcut("a", modifiers: [.command, .shift])

                Button("Mermaid 双向工作室…") {
                    store.isMermaidSheetVisible = true
                }
                .keyboardShortcut("m", modifiers: [.command, .shift])

                Divider()

                Button("AI 总结当前画布为便签") {
                    store.aiExplainBoardToStickyNote()
                }

                Button("AI 拆解选中节点") {
                    store.aiExpandSelectedNode()
                }

                Divider()

                Button("复制画布 AI 语义图谱 JSON") {
                    store.copySemanticJSONSnapshot()
                }
            }

            CommandGroup(replacing: .help) {
                Button("诺达画板使用手册") {
                    if let url = URL(string: "https://woodui.com/noda/docs/") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .keyboardShortcut("?", modifiers: .command)

                Button("访问官方网站") {
                    if let url = URL(string: "https://woodui.com/noda/") {
                        NSWorkspace.shared.open(url)
                    }
                }

                Divider()

                Button("提交问题与反馈") {
                    if let url = URL(string: "https://github.com/woodti/noda/issues") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }

        Settings {
            SettingsView(store: store)
        }
    }

    @MainActor
    private func openSupportedFiles(_ urls: [URL]) {
        for url in urls {
            let ext = url.pathExtension.lowercased()
            if ext == BoardDocument.fileExtension || ext == "excalidraw" {
                store.openBoard(at: url)
                return
            }
        }
    }

    @MainActor
    private func checkForUpdatesInteractively() {
        store.statusMessage = "正在检查更新…"
        Task { @MainActor in
            let result = await UpdateChecker.checkLatestRelease()
            store.statusMessage = nil
            let alert = NSAlert()
            switch result {
            case .upToDate(let current):
                alert.alertStyle = .informational
                alert.messageText = "已是最新版本"
                alert.informativeText = "当前使用的诺达画板 v\(current) 已是 GitHub 最新正式版本。"
                alert.addButton(withTitle: "好")
                alert.runModal()

            case .updateAvailable(let latest, let releaseURL, _):
                alert.alertStyle = .informational
                alert.messageText = "发现新版本 v\(latest)"
                alert.informativeText = "当前版本为 v\(UpdateChecker.currentBundleVersion())。\n你可以前往 GitHub Release 下载最新公证版 DMG，或通过 Homebrew 一键升级。"
                alert.addButton(withTitle: "打开下载页")
                alert.addButton(withTitle: "复制 brew 升级命令")
                alert.addButton(withTitle: "稍后")
                let resp = alert.runModal()
                if resp == .alertFirstButtonReturn {
                    NSWorkspace.shared.open(releaseURL)
                } else if resp == .alertSecondButtonReturn {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(UpdateChecker.brewUpgradeCommand, forType: .string)
                    store.statusMessage = "已复制：\(UpdateChecker.brewUpgradeCommand)"
                }

            case .failed(let message):
                alert.alertStyle = .warning
                alert.messageText = "检查更新失败"
                alert.informativeText = message
                alert.addButton(withTitle: "好")
                alert.runModal()
            }
        }
    }
}
