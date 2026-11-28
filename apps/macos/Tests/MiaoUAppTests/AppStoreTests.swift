import XCTest
import SwiftData
@testable import MiaoUApp

@MainActor
final class AppStoreTests: XCTestCase {
    private var container: ModelContainer!

    override func setUp() async throws {
        container = try ModelContainer(
            for: NoteRecord.self,
            RewriteVersion.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }

    func testGenerationKeepsVersionsAndOriginalRevisions() async throws {
        let fake = FakeRewriteClient(output: "清晨有雾，早点摊仍冒着热气。")
        let store = makeStore(fake: fake)
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        store.updateOriginal("今天起得早，有雾，吃了早点。", for: record)

        store.beginGeneration(for: record)
        await waitForIdle(store)
        XCTAssertEqual(record.versions.count, 1)
        XCTAssertEqual(record.selectedVersion?.content, fake.output)
        XCTAssertEqual(record.selectedVersion?.sourceRevision, 1)

        store.beginGeneration(for: record)
        await waitForIdle(store)
        XCTAssertEqual(record.versions.count, 2)
        XCTAssertEqual(record.latestVersion?.sourceRevision, 1)

        store.updateOriginal("今天起得早，有雾，江边有人打太极。", for: record)
        store.beginGeneration(for: record)
        await waitForIdle(store)
        XCTAssertEqual(record.versions.count, 3)
        XCTAssertEqual(record.latestVersion?.sourceRevision, 2)
        XCTAssertEqual(record.latestVersion?.sourceHash, record.originalText.miaoSHA256)
    }

    func testRestoreCreatesNewVersionWithoutOverwriting() async throws {
        let store = makeStore(fake: FakeRewriteClient(output: "第一版成品"))
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        store.updateOriginal("原文", for: record)
        store.beginGeneration(for: record)
        await waitForIdle(store)
        let first = try XCTUnwrap(record.latestVersion)
        first.content = "人工润色后的第一版"
        store.restore(first, for: record)

        XCTAssertEqual(record.versions.count, 2)
        XCTAssertEqual(record.latestVersion?.origin, .restored)
        XCTAssertEqual(record.latestVersion?.content, "人工润色后的第一版")
        XCTAssertEqual(first.content, "人工润色后的第一版")
    }

    func testFailureDoesNotSavePartialVersion() async throws {
        let fake = FakeRewriteClient(output: "半成品", error: MiaoUError.incompleteStream)
        let store = makeStore(fake: fake)
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        store.updateOriginal("原文", for: record)
        store.beginGeneration(for: record)
        await waitForIdle(store)

        XCTAssertTrue(record.versions.isEmpty)
        XCTAssertNil(store.streamingTexts[record.id])
        XCTAssertNotNil(store.generationErrors[record.id])
    }

    func testCancellationDoesNotSaveVersion() async throws {
        let fake = FakeRewriteClient(output: "尚未完成", waitsUntilCancelled: true)
        let store = makeStore(fake: fake)
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        store.updateOriginal("原文", for: record)
        store.beginGeneration(for: record)
        store.cancelGeneration(for: record)
        await waitForIdle(store)

        XCTAssertTrue(record.versions.isEmpty)
        XCTAssertFalse(store.generatingIDs.contains(record.id))
        XCTAssertNil(store.streamingTexts[record.id])
    }

    func testTitleStaysUntitledUntilRenamed() throws {
        let store = makeStore(fake: FakeRewriteClient(output: "成品内容"))
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        XCTAssertEqual(record.title, "未命名记录")

        store.updateOriginal("今天下午去江边走了很久，风很大。", for: record)
        XCTAssertEqual(record.title, "未命名记录")

        store.rename(record, to: "  江边散步  ")
        XCTAssertEqual(record.title, "江边散步")

        store.rename(record, to: "   ")
        XCTAssertEqual(record.title, "未命名记录")
    }

    func testRecordPromptOverridesGlobalAndDefault() async throws {
        let defaults = ephemeralDefaults()
        defaults.set("默认提示词内容", forKey: "defaultSystemPrompt")
        defaults.set("全局提示词内容", forKey: "globalPromptOverride")

        let fake = FakeRewriteClient(output: "妙语内容")
        let store = AppStore(modelContext: ModelContext(container), defaults: defaults) { _ in fake }
        store.newRecord()
        let record = try XCTUnwrap(store.selectedRecord)
        store.updateOriginal("随便说点什么。", for: record)

        XCTAssertEqual(store.effectiveGlobalPrompt, "全局提示词内容")
        XCTAssertEqual(store.promptOrigin(for: record), .global)
        XCTAssertEqual(store.promptForGeneration(record), "全局提示词内容")

        store.setCustomPrompt("这一篇专用的提示词", for: record)
        XCTAssertEqual(store.promptOrigin(for: record), .record)
        XCTAssertEqual(store.promptForGeneration(record), "这一篇专用的提示词")

        store.beginGeneration(for: record)
        await waitForIdle(store)
        XCTAssertEqual(fake.receivedPrompts.last ?? nil, "这一篇专用的提示词")

        store.setCustomPrompt(nil, for: record)
        XCTAssertEqual(store.promptOrigin(for: record), .global)
        XCTAssertEqual(store.promptForGeneration(record), "全局提示词内容")

        store.resetGlobalPrompt()
        XCTAssertEqual(store.promptOrigin(for: record), .standard)
        XCTAssertEqual(store.promptForGeneration(record), "默认提示词内容")
    }

    private func makeStore(fake: FakeRewriteClient) -> AppStore {
        AppStore(modelContext: ModelContext(container), defaults: ephemeralDefaults()) { _ in fake }
    }

    private func waitForIdle(_ store: AppStore) async {
        for _ in 0..<100 {
            if store.generatingIDs.isEmpty { return }
            try? await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTFail("Generation did not finish in time")
    }
}

@MainActor
private final class FakeRewriteClient: RewriteClient {
    let output: String
    let error: Error?
    let waitsUntilCancelled: Bool
    private(set) var receivedPrompts: [String?] = []

    init(output: String, error: Error? = nil, waitsUntilCancelled: Bool = false) {
        self.output = output
        self.error = error
        self.waitsUntilCancelled = waitsUntilCancelled
    }

    func streamRewrite(
        text: String,
        requestID: UUID,
        systemPrompt: String?,
        onDelta: @escaping (String) -> Void
    ) async throws -> RewriteCompletion {
        receivedPrompts.append(systemPrompt)
        if waitsUntilCancelled {
            onDelta(output)
            while !Task.isCancelled {
                try await Task.sleep(nanoseconds: 10_000_000)
            }
            throw CancellationError()
        }
        for chunk in output.map(String.init) {
            onDelta(chunk)
            try await Task.sleep(nanoseconds: 1_000_000)
        }
        if let error { throw error }
        return RewriteCompletion(model: "fake", finishReason: "stop", usage: nil)
    }
}

private func ephemeralDefaults() -> UserDefaults {
    let name = "MiaoUTests.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: name)!
    defaults.removePersistentDomain(forName: name)
    return defaults
}
