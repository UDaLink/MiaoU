import SwiftUI

struct RecordPromptView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let record: NoteRecord

    @State private var draft = ""
    @State private var statusNote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("这一篇的系统提示词")
                    .font(MiaoFonts.title)
                Text(store.promptOrigin(for: record).title)
                    .font(.caption)
                    .foregroundStyle(MiaoColors.accent)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(MiaoColors.accent.opacity(0.1), in: Capsule())
                Spacer()
            }

            Text("默认提示词由妙语内置服务提供，已经填在下面。改动只影响这一篇记录之后生成的内容，不会改动其它记录。")
                .font(.callout)
                .foregroundStyle(MiaoColors.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)

            TextEditor(text: $draft)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(MiaoColors.ink)
                .lineSpacing(4)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(MiaoColors.secondaryPaper, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(MiaoColors.border, lineWidth: 1)
                }
                .frame(minHeight: 360)

            if let statusNote {
                Text(statusNote)
                    .font(.caption)
                    .foregroundStyle(MiaoColors.secondaryInk)
            }

            HStack(spacing: 10) {
                Button("恢复默认提示词") {
                    store.setCustomPrompt(nil, for: record)
                    draft = store.promptForGeneration(record) ?? ""
                    statusNote = "已恢复为\(store.promptOrigin(for: record).title)。"
                }
                .disabled(record.customPrompt == nil)

                Spacer()

                Button("取消") { dismiss() }
                Button("保存") {
                    store.setCustomPrompt(draft, for: record)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(24)
        .frame(width: 760, height: 620)
        .background(MiaoColors.window)
        .onAppear {
            draft = store.promptForGeneration(record) ?? ""
        }
    }
}
