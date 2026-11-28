import XCTest
@testable import MiaoUApp

final class UtilityTests: XCTestCase {
    func testInputValidation() {
        XCTAssertThrowsError(try InputValidation.validate("  \n"))
        XCTAssertNoThrow(try InputValidation.validate("一段真实的话"))
        XCTAssertThrowsError(try InputValidation.validate(String(repeating: "字", count: 30_001)))
    }

    func testFileSystemSafeTitle() {
        XCTAssertEqual("清晨/有雾".fileSystemSafeTitle, "清晨-有雾")
        XCTAssertEqual("  ".fileSystemSafeTitle, "妙语")
    }

    func testBackendURLValidation() throws {
        XCTAssertEqual(try BackendURL.parse("http://127.0.0.1:8787").host, "127.0.0.1")
        XCTAssertThrowsError(try BackendURL.parse("127.0.0.1:8787"))
        XCTAssertThrowsError(try BackendURL.parse("file:///tmp/server"))
    }
}
