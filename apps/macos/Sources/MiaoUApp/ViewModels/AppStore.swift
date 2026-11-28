import Foundation
import SwiftData

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var records: [NoteRecord] = []
    @Published var searchText = ""
    @Published var selectedRecordID: UUID?
    @Published var pane: WorkspacePane = .original
    @Published var isEditingResult = false
    @Published private(set) var streamingTexts: [UUID: String] = [:]
    @Published private(set) var generatingIDs: Set<UUID> = []
    @Published var generationErrors: [UUID: String] = [:]
    @Published var backendURLString: String
    @Published var usesAutomaticBackend: Bool
    @Published var connectionState: ConnectionState = .idle
    @Published var isShowingSettings = false
    @Published var isShowingAbout = false
    @Published var alertMessage: String?
    @Published private(set) var defaultSystemPrompt: String
    @Published private(set) var globalPromptOverride: String?

    private let modelContext: ModelContext
    private let defaults: UserDefaults
    private let clientFactory: (URL) -> RewriteClient
    private var generationTasks: [UUID: Task<Void, Never>] = [:]
    private var saveTask: Task<Void, Never>?

    init(
        modelContext: ModelContext,
        defaults: UserDefaults = .standard,
        clientFactory: ((URL) -> RewriteClient)? = nil
    ) {
        self.modelContext = modelContext
        self.defaults = defaults
        self.clientFactory = clientFactory ?? { MiaoURewriteClient(baseURL: $0) }
        self.backendURLString = defaults.string(forKey: "backendURL") ?? "http://127.0.0.1:8787"
        self.usesAutomaticBackend = defaults.object(forKey: "usesAutomaticBackend") as? Bool ?? true
        self.defaultSystemPrompt = defaults.string(forKey: "defaultSystemPrompt") ?? ""
        self.globalPromptOverride = defaults.string(forKey: "globalPromptOverride")
        refresh()
        selectedRecordID = records.first?.id
        if let first = records.first {
            pane = first.selectedVersion == nil ? .original : .result
        }
    }

    var filteredRecords: [NoteRecord] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return records }
        return records.filter { record in
            record.title.localizedCaseInsensitiveContains(query)
                || record.originalText.localizedCaseInsensitiveContains(query)
                || record.versions.contains { $0.content.localizedCaseInsensitiveContains(query) }
        }
    }

    var selectedRecord: NoteRecord? {
        records.first { $0.id == selectedRecordID }
    }

    func selectRecord(_ id: UUID) {
        saveNow()
        selectedRecordID = id
        isEditingResult = false
        guard let record = selectedRecord else { return }
        pane = generatingIDs.contains(id) || record.selectedVersion != nil ? .result : .original
    }

    func newRecord() {
        saveNow()
        let now = Date()
        let record = NoteRecord(createdAt: now, updatedAt: now)
        modelContext.insert(record)
        saveNow()
        selectedRecordID = record.id
        pane = .original
        isEditingResult = false
        generationErrors[record.id] = nil
    }

    func delete(_ record: NoteRecord) {
        generationTasks[record.id]?.cancel()
        generationTasks[record.id] = nil
        generatingIDs.remove(record.id)
        streamingTexts[record.id] = nil
        generationErrors[record.id] = nil
        modelContext.delete(record)
        saveNow()
        if selectedRecordID == record.id {
            selectedRecordID = records.first?.id
            pane = records.first?.selectedVersion == nil ? .original : .result
        }
    }

    func delete(at offsets: IndexSet) {
        let visible = filteredRecords
        offsets.map { visible[$0] }.forEach(delete)
    }

    func updateOriginal(_ text: String, for record: NoteRecord) {
        record.originalText = text
        record.updatedAt = Date()
        scheduleSave()
    }

    func rename(_ record: NoteRecord, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        record.title = trimmed.isEmpty ? "未命名记录" : String(trimmed.prefix(80))
        record.updatedAt = Date()
        saveNow()
    }

    // MARK: - System prompt

    var effectiveGlobalPrompt: String? {
        if let globalPromptOverride,
           !globalPromptOverride.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return globalPromptOverride
        }
        return defaultSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? nil
            : defaultSystemPrompt
    }

    func promptForGeneration(_ record: NoteRecord) -> String? {
        if let custom = record.customPrompt,
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return custom
        }
        return effectiveGlobalPrompt
    }

    func promptOrigin(for record: NoteRecord) -> PromptOrigin {
        if let custom = record.customPrompt,
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .record
        }
        return globalPromptOverride == nil ? .standard : .global
    }

    func loadDefaultSystemPrompt() async {
        guard let url = try? BackendURL.parse(backendURLString) else { return }
        guard let document = try? await MiaoURewriteClient(baseURL: url).fetchSystemPrompt() else { return }
        defaultSystemPrompt = document.prompt
        defaults.set(document.prompt, forKey: "defaultSystemPrompt")
    }

    func saveGlobalPrompt(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == defaultSystemPrompt.trimmingCharacters(in: .whitespacesAndNewlines) {
            globalPromptOverride = nil
            defaults.removeObject(forKey: "globalPromptOverride")
        } else {
            globalPromptOverride = text
            defaults.set(text, forKey: "globalPromptOverride")
        }
    }

    func resetGlobalPrompt() {
        globalPromptOverride = nil
        defaults.removeObject(forKey: "globalPromptOverride")
    }

    func setCustomPrompt(_ text: String?, for record: NoteRecord) {
        guard let text else {
            record.customPrompt = nil
            saveNow()
            return
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let global = effectiveGlobalPrompt?.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == global {
            record.customPrompt = nil
        } else {
            record.customPrompt = text
        }
        saveNow()
    }

    func updateResult(_ text: String, version: RewriteVersion) {
        version.content = text
        version.updatedAt = Date()
        version.record?.updatedAt = Date()
        scheduleSave()
    }

    func selectVersion(_ id: UUID, for record: NoteRecord) {
        record.selectedVersionID = id
        isEditingResult = false
        saveNow()
    }

    func restore(_ version: RewriteVersion, for record: NoteRecord) {
        let number = (record.versions.map(\.generationNumber).max() ?? 0) + 1
        let restored = RewriteVersion(
            content: version.content,
            model: version.model,
            sourceRevision: version.sourceRevision,
            sourceHash: version.sourceHash,
            generationNumber: number,
            originRawValue: VersionOrigin.restored.rawValue,
            record: record
        )
        record.versions.append(restored)
        record.selectedVersionID = restored.id
        record.updatedAt = Date()
        isEditingResult = false
        saveNow()
    }

    func beginGeneration(for record: NoteRecord) {
        guard !generatingIDs.contains(record.id) else { return }
        do {
            try InputValidation.validate(record.originalText)
            let backendURL = try BackendURL.parse(backendURLString)
            beginValidatedGeneration(for: record, backendURL: backendURL)
        } catch {
            generationErrors[record.id] = error.localizedDescription
        }
    }

    private func beginValidatedGeneration(for record: NoteRecord, backendURL: URL) {
        saveNow()
        let text = record.originalText
        let hash = text.miaoSHA256
        if record.lastRevisionHash != hash {
            record.originalRevision += 1
            record.lastRevisionHash = hash
        }
        let revision = record.originalRevision
        let recordID = record.id
        let requestID = UUID()
        let client = clientFactory(backendURL)

        selectedRecordID = recordID
        pane = .result
        isEditingResult = false
        streamingTexts[recordID] = ""
        generationErrors[recordID] = nil
        generatingIDs.insert(recordID)
        saveNow()

        generationTasks[recordID] = Task { [weak self] in
            guard let self else { return }
            do {
                let completion = try await client.streamRewrite(
                    text: text,
                    requestID: requestID,
                    systemPrompt: self.promptForGeneration(record)
                ) { delta in
                    guard self.generatingIDs.contains(recordID) else { return }
                    self.streamingTexts[recordID, default: ""] += delta
                }
                guard !Task.isCancelled, self.generatingIDs.contains(recordID) else { return }

                let content = self.streamingTexts[recordID, default: ""]
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard !content.isEmpty else { throw MiaoUError.emptyResult }

                let number = (record.versions.map(\.generationNumber).max() ?? 0) + 1
                let version = RewriteVersion(
                    content: content,
                    model: completion.model,
                    sourceRevision: revision,
                    sourceHash: hash,
                    generationNumber: number,
                    record: record
                )
                record.versions.append(version)
                record.selectedVersionID = version.id
                record.updatedAt = Date()
                self.streamingTexts[recordID] = nil
                self.generatingIDs.remove(recordID)
                self.generationTasks[recordID] = nil
                self.saveNow()
            } catch is CancellationError {
                self.finishCancelledGeneration(recordID)
            } catch let error as URLError where error.code == .cancelled {
                self.finishCancelledGeneration(recordID)
            } catch {
                self.streamingTexts[recordID] = nil
                self.generatingIDs.remove(recordID)
                self.generationTasks[recordID] = nil
                self.generationErrors[recordID] = error.localizedDescription
            }
        }
    }

    func cancelGeneration(for record: NoteRecord) {
        generationTasks[record.id]?.cancel()
    }

    private func finishCancelledGeneration(_ id: UUID) {
        streamingTexts[id] = nil
        generatingIDs.remove(id)
        generationTasks[id] = nil
    }

    func updateBackendURL(_ string: String, defaults: UserDefaults = .standard) throws {
        let url = try BackendURL.parse(string)
        backendURLString = url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        usesAutomaticBackend = false
        defaults.set(false, forKey: "usesAutomaticBackend")
        defaults.set(backendURLString, forKey: "backendURL")
        connectionState = .idle
    }

    /// Points the app at the service it started itself.
    func applyAutomaticBackend(_ url: URL, defaults: UserDefaults = .standard) {
        guard usesAutomaticBackend else { return }
        backendURLString = url.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        defaults.set(true, forKey: "usesAutomaticBackend")
    }

    func useAutomaticBackend(defaults: UserDefaults = .standard) {
        usesAutomaticBackend = true
        defaults.set(true, forKey: "usesAutomaticBackend")
        connectionState = .idle
    }

    func disableAutomaticBackend(defaults: UserDefaults = .standard) {
        usesAutomaticBackend = false
        defaults.set(false, forKey: "usesAutomaticBackend")
        connectionState = .idle
    }

    func testConnection(urlString: String) async {
        connectionState = .testing
        do {
            let url = try BackendURL.parse(urlString)
            let health = try await MiaoURewriteClient(baseURL: url).checkHealth()
            connectionState = .connected(model: health.model)
        } catch {
            connectionState = .failed(message: error.localizedDescription)
        }
    }

    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        do {
            try modelContext.save()
            refresh()
        } catch {
            alertMessage = "本地保存失败：\(error.localizedDescription)"
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 400_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    private func refresh() {
        let descriptor = FetchDescriptor<NoteRecord>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        do {
            records = try modelContext.fetch(descriptor)
        } catch {
            records = []
            alertMessage = "无法读取本地记录：\(error.localizedDescription)"
        }
    }
}

enum WorkspacePane: String, CaseIterable {
    case original
    case result

    var title: String {
        switch self {
        case .original: return "记录"
        case .result: return "妙语"
        }
    }
}

enum ConnectionState: Equatable {
    case idle
    case testing
    case connected(model: String)
    case failed(message: String)
}

enum PromptOrigin {
    case standard
    case global
    case record

    var title: String {
        switch self {
        case .standard: return "默认提示词"
        case .global: return "全局自定义"
        case .record: return "本篇自定义"
        }
    }
}
