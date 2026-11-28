import XCTest
@testable import MiaoUApp

final class CloudSyncContractTests: XCTestCase {
    func testNutstoreDocumentHasStablePathAndMetadata() {
        let recordID = UUID()
        let versionID = UUID()
        let record = NoteRecord(id: recordID, title: "清晨 \"有雾\"", syncRevision: 3)
        let version = RewriteVersion(
            id: versionID,
            content: "成品正文",
            model: "deepseek-flash",
            sourceRevision: 2,
            sourceHash: "abc123",
            generationNumber: 4,
            record: record
        )

        let document = NutstoreMarkdownSerializer.render(record: record, version: version)
        XCTAssertEqual(document.relativePath, "MiaoU/records/\(recordID.uuidString)/\(versionID.uuidString).md")
        XCTAssertEqual(document.revision, 3)
        XCTAssertTrue(document.body.contains("schema_version: 1"))
        XCTAssertTrue(document.body.contains("source_revision: 2"))
        XCTAssertTrue(document.body.contains("title: \"清晨 \\\"有雾\\\"\""))
        XCTAssertTrue(document.body.hasSuffix("---\n\n成品正文\n"))
    }

    func testConnectionNeverContainsApplicationPassword() {
        let connection = SyncConnectionConfiguration.nutstore(account: "person@example.com")
        XCTAssertEqual(connection.providerID, "nutstore-webdav")
        XCTAssertEqual(connection.endpoint.absoluteString, "https://dav.jianguoyun.com/dav/")
        let mirror = Mirror(reflecting: connection)
        XCTAssertFalse(mirror.children.contains { $0.label?.contains("password") == true })
    }
}
