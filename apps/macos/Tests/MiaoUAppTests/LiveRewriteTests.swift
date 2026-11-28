import XCTest
@testable import MiaoUApp

@MainActor
final class LiveRewriteTests: XCTestCase {
    func testLiveBackendWhenExplicitlyEnabled() async throws {
        guard ProcessInfo.processInfo.environment["MIAOU_LIVE_TEST"] == "1" else {
            throw XCTSkip("Set MIAOU_LIVE_TEST=1 with the local backend running")
        }

        let client = MiaoURewriteClient(baseURL: URL(string: "http://127.0.0.1:8787")!)
        var text = ""
        do {
            let completion = try await client.streamRewrite(
                text: "傍晚下雨，我没带伞，楼下卖红薯的人让我在他的棚子里站了一会儿。",
                requestID: UUID(),
                systemPrompt: nil
            ) { delta in
                text += delta
            }
            XCTAssertEqual(completion.model, "deepseek-flash")
            XCTAssertEqual(completion.finishReason, "stop")
            XCTAssertFalse(text.isEmpty)
        } catch {
            XCTFail("Live rewrite failed with \(type(of: error)): \(String(describing: error))")
        }
    }
}
