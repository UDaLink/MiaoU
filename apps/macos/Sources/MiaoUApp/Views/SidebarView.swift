import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var store: AppStore
    @State private var renameTarget: NoteRecord?
    @State private var renameDraft = ""

    var body: some View {
        List(selection: Binding<UUID?>(
            get: { store.selectedRecordID },
            set: { if let id = $0 { store.selectRecord(id) } }
        )) {
            ForEach(store.filteredRecords, id: \.id) { record in
                SidebarRow(record: record, isGenerating: store.generatingIDs.contains(record.id))
                    .tag(record.id)
                    .contextMenu {
                        Button("重命名") {
                            renameDraft = record.title
                            renameTarget = record
                        }
                        Divider()
                        Button("删除记录", role: .destructive) { store.delete(record) }
                    }
            }
            .onDelete(perform: store.delete)
        }
        .listStyle(.sidebar)
        .searchable(text: $store.searchText, placement: .sidebar, prompt: "搜索记录与妙语")
        .alert("重命名记录", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("记录标题", text: $renameDraft)
            Button("保存") {
                if let record = renameTarget {
                    store.rename(record, to: renameDraft)
                }
                renameTarget = nil
            }
            Button("取消", role: .cancel) { renameTarget = nil }
        } message: {
            Text("标题只影响列表显示和导出文件名，不会改动记录内容。")
        }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { store.newRecord() } label: {
                    Label("新建记录", systemImage: "square.and.pencil")
                }
                .help("新建记录（⌘N）")
            }
        }
        .safeAreaInset(edge: .bottom) {
            HStack {
                Text("\(store.records.count) 篇记录")
                    .font(.caption)
                    .foregroundStyle(MiaoColors.secondaryInk)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(MiaoColors.secondaryPaper)
        }
        .overlay {
            if store.records.isEmpty {
                ContentUnavailableView {
                    Label("从一句口水话开始", systemImage: "text.quote")
                } description: {
                    Text("新建一篇记录，想到哪里就说到哪里。")
                } actions: {
                    Button("新建记录") { store.newRecord() }
                }
            } else if store.filteredRecords.isEmpty {
                ContentUnavailableView.search(text: store.searchText)
            }
        }
    }
}

private struct SidebarRow: View {
    let record: NoteRecord
    let isGenerating: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(record.title)
                    .font(.headline)
                    .foregroundStyle(MiaoColors.ink)
                    .lineLimit(1)
                Spacer()
                if isGenerating {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            Text(preview)
                .font(.subheadline)
                .foregroundStyle(MiaoColors.secondaryInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            HStack {
                Text(record.updatedAt.miaoListDescription)
                Spacer()
                if !record.versions.isEmpty {
                    Text("\(record.versions.count) 个版本")
                }
            }
            .font(.caption)
            .foregroundStyle(MiaoColors.secondaryInk.opacity(0.8))
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }

    private var preview: String {
        if isGenerating { return "正在生成新的妙语…" }
        if let content = record.latestVersion?.content, !content.isEmpty {
            return content.replacingOccurrences(of: "\n", with: " ")
        }
        if !record.originalText.isEmpty {
            return record.originalText.replacingOccurrences(of: "\n", with: " ")
        }
        return "尚未写下内容"
    }
}
