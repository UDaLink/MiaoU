import XCTest
@testable import MiaoUApp

@MainActor
final class ExportServiceTests: XCTestCase {
    func testMarkdownAndTXTMetadata() {
        XCTAssertEqual(ExportFormat.markdown.fileExtension, "md")
        XCTAssertEqual(ExportFormat.plainText.fileExtension, "txt")
        XCTAssertEqual(ExportFormat.allCases.count, 2)
    }

    func testUTF8FileWriting() throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("MiaoU-Export-\(UUID().uuidString).md")
        let content = "一段中文成品。\n\n第二段。"
        try ExportService.write(content, to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        XCTAssertEqual(try String(contentsOf: url, encoding: .utf8), content)
    }
}
