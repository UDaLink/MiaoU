import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @EnvironmentObject private var backend: BackendManager
    @Environment(\.dismiss) private var dismiss

    @State private var urlString = ""
    @State private var isShowingKeySetup = false
    @State private var isRestarting = false
    @State private var promptDraft = ""
    @State private var promptNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("设置")
                .font(MiaoFonts.title)

            Form {
                Section("生成服务") {
                    LabeledContent("状态") {
                        serviceStatus
                    }

                    if backend.hasAPIKey {
                        LabeledContent("DeepSeek Key") {
                            Text("已保存在系统钥匙串")
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack(spacing: 10) {
                        Button(backend.hasAPIKey ? "更换 Key" : "填写 Key") {
                            isShowingKeySetup = true
                        }
                        if case .failed = backend.status {
                            Button(isRestarting ? "正在启动…" : "重试") {
                                Task { await restartService() }
                            }
                            .disabled(isRestarting)
                        }
                        Spacer()
                    }
                }

                Section("系统提示词") {
                    Text("默认提示词由内置服务提供，下面已填入。修改后，所有没有单独设置提示词的记录都会使用这一份；只影响下一次生成。")
                        .font(.callout)
                        .foregroundStyle(MiaoColors.secondaryInk)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)

                    TextEditor(text: $promptDraft)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(MiaoColors.ink)
                        .lineSpacing(3)
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .background(MiaoColors.secondaryPaper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(MiaoColors.border, lineWidth: 1)
                        }
                        .frame(minHeight: 200)

                    HStack(spacing: 10) {
                        Button("保存提示词") {
                            store.saveGlobalPrompt(promptDraft)
                            promptDraft = store.effectiveGlobalPrompt ?? store.defaultSystemPrompt
                            promptNote = "已保存全局提示词"
                        }
                        Button("恢复默认") {
                            store.resetGlobalPrompt()
                            promptDraft = store.defaultSystemPrompt
                            promptNote = "已恢复为内置默认提示词"
                        }
                        Spacer()
                        if let promptNote {
                            Text(promptNote)
                                .font(.caption)
                                .foregroundStyle(MiaoColors.secondaryInk)
                        }
                    }
                }

                Section("数据") {
                    Text("记录与妙语只保存在这台 Mac 上。生成时，记录内容会经本机内置服务发送给 DeepSeek，妙语不保存、不记录你的内容。")
                        .font(.callout)
                        .foregroundStyle(MiaoColors.secondaryInk)
                        .lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Section {
                    DisclosureGroup("高级") {
                        Toggle("自动启动内置生成服务", isOn: automaticBinding)

                        TextField("服务地址", text: $urlString, prompt: Text("http://127.0.0.1:8787"))
                            .textFieldStyle(.roundedBorder)
                            .disabled(store.usesAutomaticBackend)

                        HStack {
                            Button("测试连接") {
                                Task { await store.testConnection(urlString: store.usesAutomaticBackend ? store.backendURLString : urlString) }
                            }
                            .disabled(store.connectionState == .testing)
                            Spacer()
                            if !store.usesAutomaticBackend {
                                Button("保存地址") {
                                    do {
                                        try store.updateBackendURL(urlString)
                                    } catch {
                                        store.connectionState = .failed(message: error.localizedDescription)
                                    }
                                }
                            }
                        }

                        connectionStatus
                    }
                }
            }
            .formStyle(.grouped)

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("完成") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 620, height: 720)
        .background(MiaoColors.window)
        .sheet(isPresented: $isShowingKeySetup) {
            KeySetupView(isFirstRun: !backend.hasAPIKey)
                .environmentObject(backend)
                .environmentObject(store)
        }
        .onChange(of: isShowingKeySetup) { _, isShowing in
            if !isShowing, case .running(let url) = backend.status {
                store.applyAutomaticBackend(url)
            }
        }
        .onAppear {
            urlString = store.backendURLString
            promptDraft = store.effectiveGlobalPrompt ?? store.defaultSystemPrompt
            if promptDraft.isEmpty {
                Task {
                    await store.loadDefaultSystemPrompt()
                    promptDraft = store.effectiveGlobalPrompt ?? store.defaultSystemPrompt
                }
            }
            if store.usesAutomaticBackend, !backend.hasAPIKey {
                Task { await backend.start() }
            }
        }
    }

    private var automaticBinding: Binding<Bool> {
        Binding(
            get: { store.usesAutomaticBackend },
            set: { newValue in
                if newValue {
                    store.useAutomaticBackend()
                    Task { await restartService() }
                } else {
                    store.disableAutomaticBackend()
                }
            }
        )
    }

    private func restartService() async {
        isRestarting = true
        await backend.start()
        if case .running(let url) = backend.status {
            store.applyAutomaticBackend(url)
        }
        isRestarting = false
    }

    @ViewBuilder
    private var serviceStatus: some View {
        switch backend.status {
        case .idle:
            Text("未启动")
                .foregroundStyle(.secondary)
        case .starting:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("正在启动…")
            }
        case .running:
            Label("运行中", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .needsKey:
            Label("还缺一个 Key", systemImage: "key.slash")
                .foregroundStyle(.orange)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var connectionStatus: some View {
        switch store.connectionState {
        case .idle:
            Label("尚未测试当前地址", systemImage: "network")
                .foregroundStyle(MiaoColors.secondaryInk)
        case .testing:
            HStack {
                ProgressView().controlSize(.small)
                Text("正在连接…")
            }
        case .connected(let model):
            Label("连接成功 · \(model)", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 18) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(MiaoColors.accent)
                    .frame(width: 88, height: 88)
                Text("妙")
                    .font(.custom("Songti SC", size: 48))
                    .foregroundStyle(.white)
            }
            .padding(.top, 12)

            Text("妙语")
                .font(.system(size: 30, weight: .semibold, design: .serif))
            Text("MiaoU")
                .foregroundStyle(MiaoColors.secondaryInk)

            Text("让口水话重新伟大")
                .font(.custom("Songti SC", size: 19))
                .padding(.vertical, 6)

            Text("你负责真实地记录，妙语负责理解整篇文字，\n让合适的表达从内容里自然生长。")
                .multilineTextAlignment(.center)
                .foregroundStyle(MiaoColors.secondaryInk)
                .lineSpacing(5)

            Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0")")
                .font(.caption)
                .foregroundStyle(MiaoColors.secondaryInk)

            Button("好") { dismiss() }
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)
        }
        .padding(32)
        .frame(width: 420, height: 440)
        .background(MiaoColors.window)
    }
}
