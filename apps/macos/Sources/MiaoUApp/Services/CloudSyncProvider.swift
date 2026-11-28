import Foundation

/// Platform-neutral connection settings. Secrets are deliberately not part of this value.
struct SyncConnectionConfiguration: Codable, Equatable {
    let providerID: String
    let endpoint: URL
    let account: String

    static func nutstore(account: String) -> SyncConnectionConfiguration {
        SyncConnectionConfiguration(
            providerID: "nutstore-webdav",
            endpoint: URL(string: "https://dav.jianguoyun.com/dav/")!,
            account: account
        )
    }
}

/// Implemented later with macOS Keychain and each platform's native secret store.
protocol SyncCredentialStoring {
    func secret(for providerID: String, account: String) throws -> Data?
    func saveSecret(_ secret: Data, providerID: String, account: String) throws
    func deleteSecret(providerID: String, account: String) throws
}

struct SyncRemoteDocument: Equatable {
    let relativePath: String
    let body: String
    let revision: Int
}

/// Shared contract for future Nutstore, account-backed sync and other remote stores.
/// No provider is enabled in the local-first MVP.
protocol CloudSyncProvider {
    var providerID: String { get }
    func validate(configuration: SyncConnectionConfiguration) async throws
    func upload(_ document: SyncRemoteDocument) async throws
    func download(relativePath: String) async throws -> SyncRemoteDocument
    func delete(relativePath: String) async throws
}

enum NutstoreMarkdownSerializer {
    static let schemaVersion = 1

    static func relativePath(record: NoteRecord, version: RewriteVersion) -> String {
        "MiaoU/records/\(record.id.uuidString)/\(version.id.uuidString).md"
    }

    static func render(record: NoteRecord, version: RewriteVersion) -> SyncRemoteDocument {
        let updated = ISO8601DateFormatter().string(from: version.updatedAt)
        let metadata = [
            ("schema_version", String(schemaVersion)),
            ("app", "MiaoU"),
            ("title", yamlQuoted(record.title)),
            ("record_id", record.id.uuidString),
            ("version_id", version.id.uuidString),
            ("generation_number", String(version.generationNumber)),
            ("source_revision", String(version.sourceRevision)),
            ("source_sha256", version.sourceHash),
            ("origin", version.originRawValue),
            ("model", yamlQuoted(version.model)),
            ("updated_at", updated)
        ]
        let frontMatter = metadata.map { "\($0.0): \($0.1)" }.joined(separator: "\n")
        return SyncRemoteDocument(
            relativePath: relativePath(record: record, version: version),
            body: "---\n\(frontMatter)\n---\n\n\(version.content)\n",
            revision: record.syncRevision
        )
    }

    private static func yamlQuoted(_ value: String) -> String {
        let escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
        return "\"\(escaped)\""
    }
}
