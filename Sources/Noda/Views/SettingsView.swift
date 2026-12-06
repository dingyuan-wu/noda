import AppKit
import NodaCore
import SwiftUI

struct SettingsView: View {
    @Bindable var store: BoardStore

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("通用", systemImage: "gearshape") }

            aiTab
                .tabItem { Label("AI 与提示词", systemImage: "sparkles") }

            aboutTab
                .tabItem { Label("关于与反馈", systemImage: "info.circle") }
        }
        .frame(width: 540, height: 390)
    }

    private var generalTab: some View {
        Form {
            Section("画布默认体验") {
                Picker("当前画布画风", selection: Binding(
                    get: { store.document.renderStyle },
                    set: { store.setRenderStyle($0) }
                )) {
                    Text("手绘风格").tag(RenderStyle.sketchy)
                    Text("精准架构").tag(RenderStyle.architectural)
                }

                Picker("画布背景主题", selection: Binding(
                    get: { store.document.themePreset },
                    set: { store.setThemePreset($0) }
                )) {
                    ForEach(CanvasThemePreset.allCases.filter { $0 != .custom }) { preset in
                        Text(preset.chineseName).tag(preset)
                    }
                }

                Picker("底纹图案", selection: Binding(
                    get: { store.document.background },
                    set: {
                        store.document.background = $0
                        store.bumpRevision()
                        store.saveCurrentBoard(silent: true)
                    }
                )) {
                    ForEach(CanvasBackground.allCases) { pat in
                        Text(pat.chineseName).tag(pat)
                    }
                }

                Toggle("显示画布小地图", isOn: $store.showMinimap)
                Toggle("默认吸附网格", isOn: Binding(
                    get: { store.document.snapToGrid },
                    set: { store.document.snapToGrid = $0 }
                ))
            }

            Section("本地存储（Local-First）") {
                LabeledContent("画板目录") {
                    HStack(spacing: 8) {
                        Text(store.workspace.rootURL.path)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Button("在 Finder 显示") {
                            NSWorkspace.shared.open(store.workspace.rootURL)
                        }
                        .controlSize(.small)
                    }
                }

                LabeledContent("Skills 目录") {
                    Button("打开 Skills 文件夹") {
                        try? store.skillLibrary.ensureDirectory()
                        NSWorkspace.shared.open(store.skillLibrary.skillsDirectory)
                    }
                    .controlSize(.small)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var aiTab: some View {
        Form {
            Section("模型引擎") {
                Picker("AI 提供方", selection: $store.aiSettings.provider) {
                    ForEach(AIProviderKind.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }

                if store.aiSettings.provider == .deepseekFlash {
                    LabeledContent("密钥来源") {
                        Label(
                            AIDiagramService.hasDeepSeekKey() ? "已从 ~/.env 或 ./.env 读取 DEEPSEEK_API" : "未检测到 DEEPSEEK_API",
                            systemImage: AIDiagramService.hasDeepSeekKey() ? "checkmark.circle.fill" : "exclamationmark.triangle"
                        )
                        .foregroundStyle(AIDiagramService.hasDeepSeekKey() ? .green : .orange)
                        .font(.caption)
                    }
                    TextField("模型名称", text: $store.aiSettings.deepseekModel)
                    TextField("API Endpoint", text: $store.aiSettings.deepseekBaseURL)
                    SecureField("覆盖 Key（可选，留空读 .env）", text: $store.aiSettings.customAPIKey)
                } else if store.aiSettings.provider == .appleIntelligence {
                    LabeledContent("端侧模型状态") {
                        Text(AIDiagramService.isAppleIntelligenceAvailable ? "可用（完全本地离线）" : "当前设备未启用")
                            .foregroundStyle(AIDiagramService.isAppleIntelligenceAvailable ? .green : .secondary)
                    }
                } else {
                    TextField("API Endpoint", text: $store.aiSettings.customBaseURL)
                    TextField("模型名称", text: $store.aiSettings.customModel)
                    SecureField("API Key", text: $store.aiSettings.customAPIKey)
                }

                Slider(value: $store.aiSettings.temperature, in: 0...1, step: 0.05) {
                    Text("Temperature (\(String(format: "%.2f", store.aiSettings.temperature)))")
                }
            }

            Section("基础 System Prompt") {
                TextEditor(text: $store.aiSettings.customSystemPrompt)
                    .font(.system(size: 11.5, design: .monospaced))
                    .frame(height: 86)
                Button("恢复默认提示词") {
                    store.aiSettings.customSystemPrompt = AISettings.defaultSystemPrompt
                    store.persistAISettings()
                }
                .controlSize(.small)
            }
        }
        .formStyle(.grouped)
        .onChange(of: store.aiSettings) { _, _ in
            store.persistAISettings()
        }
    }

    private var aboutTab: some View {
        VStack(spacing: 14) {
            Spacer()
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 64, height: 64)

            Text("诺达画板 (Noda)")
                .font(.title3.weight(.semibold))

            Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0") · 纯 Swift 原生 macOS 26+")
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("本地优先、AI 原生、免费开源（MIT）。所有画板与资源仅存于本机，密钥仅在运行时读取 .env。")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            HStack(spacing: 12) {
                Button("提交问题与反馈") {
                    if let url = URL(string: "https://github.com/woodti/noda/issues") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)

                Button("查看开源仓库") {
                    if let url = URL(string: "https://github.com/woodti/noda") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(.bordered)
            }
            Spacer()
        }
        .padding(24)
    }
}
