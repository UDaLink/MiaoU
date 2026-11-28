import SwiftUI

struct KeySetupView: View {
    @EnvironmentObject private var backend: BackendManager
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss

    var isFirstRun: Bool = true

    @State private var key = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(isFirstRun ? "还差一步" : "更换 DeepSeek Key")
                .font(MiaoFonts.title)

            Text("妙语要调用 DeepSeek 才能把文字写好。Key 只保存在这台 Mac 的系统钥匙串里，不会进入 App，也不会写进任何日志或文件。")
                .font(.callout)
                .foregroundStyle(MiaoColors.secondaryInk)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)

            SecureField("sk-…", text: $key)
                .textFieldStyle(.roundedBorder)
                .font(.system(.body, design: .monospaced))
                .onSubmit { if canSave { save() } }

            if let errorMessage {
                Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 12) {
                Link("去 DeepSeek 获取 Key", destination: URL(string: "https://platform.deepseek.com/api_keys")!)
                    .font(.callout)
                Spacer()
                Button("稍后") { dismiss() }
                Button(isSaving ? "正在准备…" : "保存并开始") { save() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!canSave || isSaving)
            }
        }
        .padding(28)
        .frame(width: 520)
        .background(MiaoColors.window)
    }

    private var canSave: Bool {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return false }
        return trimmed.hasPrefix("sk-") && trimmed.count >= 24
    }

    private func save() {
        isSaving = true
        errorMessage = nil
        Task {
            do {
                let url = try await backend.saveKey(key)
                store.useAutomaticBackend()
                store.applyAutomaticBackend(url)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSaving = false
        }
    }
}
