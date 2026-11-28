import SwiftUI

struct WorkspaceView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        Group {
            if let record = store.selectedRecord {
                VStack(spacing: 0) {
                    WorkspaceHeader(record: record)
                    Divider().overlay(MiaoColors.border)

                    if let error = store.generationErrors[record.id] {
                        GenerationErrorBanner(message: error) {
                            store.beginGeneration(for: record)
                        }
                    }

                    if store.pane == .original {
                        OriginalEditor(record: record)
                    } else {
                        ResultWorkspace(record: record)
                    }
                }
                .background(MiaoColors.paper)
            } else {
                ContentUnavailableView {
                    Label("妙语", systemImage: "text.quote")
                        .font(.title)
                } description: {
                    Text("让口水话重新伟大。\n新建一篇记录，从真实的一句话开始。")
                        .multilineTextAlignment(.center)
                } actions: {
                    Button("新建记录") { store.newRecord() }
                }
                .background(MiaoColors.paper)
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let record = store.selectedRecord {
                    if store.generatingIDs.contains(record.id) {
                        Button {
                            store.cancelGeneration(for: record)
                        } label: {
                            Label("取消生成", systemImage: "stop.circle")
                        }
                        .help("取消生成；不会保存半成品")
                    } else {
                        Button {
                            store.beginGeneration(for: record)
                        } label: {
                            Label(record.latestVersion == nil ? "生成妙语" : "重新生成", systemImage: "sparkles")
                        }
                        .help("从当前记录生成（⌘Return）")
                    }
                }
                Button {
                    store.isShowingSettings = true
                } label: {
                    Label("设置", systemImage: "gearshape")
                }
            }
        }
    }
}

private struct WorkspaceHeader: View {
    @EnvironmentObject private var store: AppStore
    let record: NoteRecord

    @State private var isRenamingTitle = false
    @State private var titleDraft = ""
    @State private var isShowingPrompt = false
    @FocusState private var titleFocused: Bool

    var body: some View {
        HStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                if isRenamingTitle {
                    TextField("记录标题", text: $titleDraft)
                        .textFieldStyle(.plain)
                        .font(MiaoFonts.title)
                        .foregroundStyle(MiaoColors.ink)
                        .focused($titleFocused)
                        .frame(maxWidth: 360, alignment: .leading)
                        .onSubmit { commitTitle() }
                        .onChange(of: titleFocused) { _, focused in
                            if !focused && isRenamingTitle { commitTitle() }
                        }
                } else {
                    Text(record.title)
                        .font(MiaoFonts.title)
                        .foregroundStyle(MiaoColors.ink)
                        .lineLimit(1)
                        .contentShape(Rectangle())
                        .onTapGesture { beginRenaming() }
                        .help("点击修改标题")
                }

                HStack(spacing: 8) {
                    Text("更新于 \(record.updatedAt.miaoFullDescription)")
                    Text("·")
                    Text("提示词：\(store.promptOrigin(for: record).title)")
                        .foregroundStyle(store.promptOrigin(for: record) == .standard
                                         ? MiaoColors.secondaryInk
                                         : MiaoColors.accent)
                }
                .font(.caption)
                .foregroundStyle(MiaoColors.secondaryInk)
            }
            Spacer()

            if store.generatingIDs.contains(record.id) {
                Label("正在生成", systemImage: "circle.dotted")
                    .font(.callout)
                    .foregroundStyle(MiaoColors.accent)
            }

            Button {
                isShowingPrompt = true
            } label: {
                Label("提示词", systemImage: "text.alignleft")
            }
            .help("查看或修改这一篇的系统提示词")

            Picker("工作区", selection: Binding(
                get: { store.pane },
                set: { store.pane = $0; store.isEditingResult = false }
            )) {
                ForEach(WorkspacePane.allCases, id: \.self) { pane in
                    Text(pane.title).tag(pane)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .background(MiaoColors.secondaryPaper)
        .sheet(isPresented: $isShowingPrompt) {
            RecordPromptView(record: record)
                .environmentObject(store)
        }
    }

    private func beginRenaming() {
        titleDraft = record.title
        isRenamingTitle = true
        DispatchQueue.main.async { titleFocused = true }
    }

    private func commitTitle() {
        guard isRenamingTitle else { return }
        store.rename(record, to: titleDraft)
        isRenamingTitle = false
    }
}

private struct OriginalEditor: View {
    @EnvironmentObject private var store: AppStore
    let record: NoteRecord

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                if record.originalText.isEmpty {
                    Text("想到什么，就怎么说。\n不用组织语言，也不用管像不像一篇文章。")
                        .font(MiaoFonts.editing)
                        .foregroundStyle(MiaoColors.secondaryInk.opacity(0.65))
                        .lineSpacing(7)
                        .padding(.horizontal, 38)
                        .padding(.vertical, 36)
                        .allowsHitTesting(false)
                }
                TextEditor(text: Binding(
                    get: { record.originalText },
                    set: { store.updateOriginal($0, for: record) }
                ))
                .font(MiaoFonts.editing)
                .foregroundStyle(MiaoColors.ink)
                .lineSpacing(7)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.automatic)
                .padding(.horizontal, 28)
                .padding(.vertical, 24)
            }
            .background(MiaoColors.paper)

            Divider().overlay(MiaoColors.border)
            HStack {
                Text("记录 · \(record.originalText.count) 字")
                Spacer()
                Text("自动保存在这台 Mac")
            }
            .font(.caption)
            .foregroundStyle(MiaoColors.secondaryInk)
            .padding(.horizontal, 24)
            .padding(.vertical, 10)
            .background(MiaoColors.secondaryPaper)
        }
    }
}

private struct ResultWorkspace: View {
    @EnvironmentObject private var store: AppStore
    let record: NoteRecord
    @State private var copied = false

    var body: some View {
        if store.generatingIDs.contains(record.id) {
            StreamingResult(text: store.streamingTexts[record.id, default: ""])
        } else if let version = record.selectedVersion {
            VStack(spacing: 0) {
                versionBar(version)
                Divider().overlay(MiaoColors.border)

                if store.isEditingResult {
                    TextEditor(text: Binding(
                        get: { version.content },
                        set: { store.updateResult($0, version: version) }
                    ))
                    .font(MiaoFonts.editing)
                    .foregroundStyle(MiaoColors.ink)
                    .lineSpacing(7)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 24)
                    .background(MiaoColors.paper)
                } else {
                    ReadingView(content: version.content)
                }

                Divider().overlay(MiaoColors.border)
                resultFooter(version)
            }
        } else {
            ContentUnavailableView {
                Label("这篇记录还没有妙语", systemImage: "doc.text")
            } description: {
                Text("妙语会通读整篇记录，自主决定最合适的表达。\n不提供模板，也不强求文体。")
                    .multilineTextAlignment(.center)
            } actions: {
                Button("生成妙语") { store.beginGeneration(for: record) }
            }
            .background(MiaoColors.paper)
        }
    }

    private func versionBar(_ version: RewriteVersion) -> some View {
        HStack(spacing: 12) {
            Picker("妙语版本", selection: Binding(
                get: { record.selectedVersion?.id ?? version.id },
                set: { store.selectVersion($0, for: record) }
            )) {
                ForEach(record.orderedVersions, id: \.id) { item in
                    Text(item.origin == .restored ? "版本 \(item.generationNumber) · 恢复" : "版本 \(item.generationNumber)")
                        .tag(item.id)
                }
            }
            .labelsHidden()
            .frame(width: 150)

            Text(version.createdAt.miaoFullDescription)
                .font(.caption)
                .foregroundStyle(MiaoColors.secondaryInk)

            if version.id != record.latestVersion?.id {
                Button {
                    store.restore(version, for: record)
                } label: {
                    Label("恢复为新版本", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(.borderless)
            }

            Spacer()
            Button {
                store.isEditingResult.toggle()
            } label: {
                Label(store.isEditingResult ? "阅读" : "编辑", systemImage: store.isEditingResult ? "book" : "pencil")
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 10)
        .background(MiaoColors.secondaryPaper)
    }

    private func resultFooter(_ version: RewriteVersion) -> some View {
        HStack(spacing: 12) {
            Text("\(version.model) · 对应记录第 \(version.sourceRevision) 版")
                .font(.caption)
                .foregroundStyle(MiaoColors.secondaryInk)
            Spacer()
            Button {
                ExportService.copy(version.content)
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    copied = false
                }
            } label: {
                Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            Menu {
                ForEach(ExportFormat.allCases, id: \.self) { format in
                    Button(format.title) { export(version, as: format) }
                }
            } label: {
                Label("导出", systemImage: "square.and.arrow.up")
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 11)
        .background(MiaoColors.secondaryPaper)
    }

    private func export(_ version: RewriteVersion, as format: ExportFormat) {
        do {
            try ExportService.export(content: version.content, title: record.title, format: format)
        } catch {
            store.alertMessage = "导出失败：\(error.localizedDescription)"
        }
    }
}

private struct StreamingResult: View {
    let text: String

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(text.isEmpty ? "妙语正在理解整篇记录…" : "正在书写…")
                    .foregroundStyle(MiaoColors.secondaryInk)
                Spacer()
                Text("完成前不会保存为正式版本")
                    .font(.caption)
                    .foregroundStyle(MiaoColors.secondaryInk)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .background(MiaoColors.secondaryPaper)
            Divider().overlay(MiaoColors.border)

            if text.isEmpty {
                Spacer()
                Image(systemName: "text.quote")
                    .font(.system(size: 36))
                    .foregroundStyle(MiaoColors.accent.opacity(0.5))
                Spacer()
            } else {
                ReadingView(content: text, showBottomAnchor: true)
            }
        }
        .background(MiaoColors.paper)
    }
}

private struct ReadingView: View {
    let content: String
    var showBottomAnchor = false

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text(styled)
                        .font(MiaoFonts.reading)
                        .foregroundStyle(MiaoColors.ink)
                        .lineSpacing(8)
                        .textSelection(.enabled)
                        .frame(maxWidth: 760, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 40)
                        .padding(.vertical, 36)

                    if showBottomAnchor {
                        Color.clear
                            .frame(height: 1)
                            .id("stream-bottom")
                    }
                }
            }
            .onChange(of: content) {
                guard showBottomAnchor else { return }
                withAnimation(.easeOut(duration: 0.12)) {
                    proxy.scrollTo("stream-bottom", anchor: .bottom)
                }
            }
        }
        .background(MiaoColors.paper)
    }

    /// Keeps every newline the model wrote while still understanding inline
    /// emphasis, so paragraphs and poem lines survive instead of collapsing
    /// into one block.
    private var styled: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: content, options: options)) ?? AttributedString(content)
    }
}

private struct GenerationErrorBanner: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
            Button("重试", action: retry)
        }
        .font(.callout)
        .foregroundStyle(.orange)
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .background(Color.orange.opacity(0.08))
    }
}
