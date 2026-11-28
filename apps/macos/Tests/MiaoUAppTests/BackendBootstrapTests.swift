import XCTest
import SwiftData
@testable import MiaoUApp

final class BackendBootstrapTests: XCTestCase {
    func testInMemorySecretStoreRoundTrip() {
        let secrets = InMemorySecretStore()
        XCTAssertNil(secrets.read(service: "com.miaou.test", account: "api-key"))
        XCTAssertTrue(secrets.save("sk-test-value-123456789012", service: "com.miaou.test", account: "api-key"))
        XCTAssertEqual(secrets.read(service: "com.miaou.test", account: "api-key"), "sk-test-value-123456789012")
        secrets.remove(service: "com.miaou.test", account: "api-key")
        XCTAssertNil(secrets.read(service: "com.miaou.test", account: "api-key"))
    }

    func testLocalPortPickerReturnsAnAvailablePort() {
        let port = LocalPortPicker.firstAvailable(startingAt: 47821)
        XCTAssertNotNil(port)
        if let port {
            XCTAssertTrue(LocalPortPicker.isAvailable(port))
        }
    }

    @MainActor
    func testAutomaticBackendIsOnByDefaultAndManualAddressTurnsItOff() throws {
        let container = try ModelContainer(
            for: NoteRecord.self,
            RewriteVersion.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let name = "MiaoUBackendTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)

        let store = AppStore(modelContext: ModelContext(container), defaults: defaults)
        XCTAssertTrue(store.usesAutomaticBackend)

        store.applyAutomaticBackend(try XCTUnwrap(URL(string: "http://127.0.0.1:47821")))
        XCTAssertEqual(store.backendURLString, "http://127.0.0.1:47821")

        try store.updateBackendURL("http://127.0.0.1:8787")
        XCTAssertFalse(store.usesAutomaticBackend)
        XCTAssertEqual(store.backendURLString, "http://127.0.0.1:8787")

        // A manual address must not be overwritten by the bundled service.
        store.applyAutomaticBackend(try XCTUnwrap(URL(string: "http://127.0.0.1:49999")))
        XCTAssertEqual(store.backendURLString, "http://127.0.0.1:8787")
    }
}
