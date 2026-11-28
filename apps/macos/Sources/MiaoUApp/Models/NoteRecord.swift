import Foundation
import SwiftData

@Model
final class NoteRecord {
    @Attribute(.unique) var id: UUID
    var title: String
    var originalText: String
    var createdAt: Date
    var updatedAt: Date
    var originalRevision: Int
    var lastRevisionHash: String
    var selectedVersionID: UUID?
    /// Reserved for a future account system; nil always means local-only ownership.
    var ownerID: String?
    /// Monotonic remote-sync revision reserved for providers such as Nutstore WebDAV.
    var syncRevision: Int = 0
    /// Per-record system prompt override. Nil means the record follows the global prompt.
    var customPrompt: String?

    @Relationship(deleteRule: .cascade, inverse: \RewriteVersion.record)
    var versions: [RewriteVersion]

    init(
        id: UUID = UUID(),
        title: String = "未命名记录",
        originalText: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        originalRevision: Int = 0,
        lastRevisionHash: String = "",
        selectedVersionID: UUID? = nil,
        ownerID: String? = nil,
        syncRevision: Int = 0,
        customPrompt: String? = nil,
        versions: [RewriteVersion] = []
    ) {
        self.id = id
        self.title = title
        self.originalText = originalText
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.originalRevision = originalRevision
        self.lastRevisionHash = lastRevisionHash
        self.selectedVersionID = selectedVersionID
        self.ownerID = ownerID
        self.syncRevision = syncRevision
        self.customPrompt = customPrompt
        self.versions = versions
    }

    var orderedVersions: [RewriteVersion] {
        versions.sorted { $0.generationNumber > $1.generationNumber }
    }

    var latestVersion: RewriteVersion? {
        orderedVersions.first
    }

    var selectedVersion: RewriteVersion? {
        if let selectedVersionID,
           let selected = versions.first(where: { $0.id == selectedVersionID }) {
            return selected
        }
        return latestVersion
    }
}

@Model
final class RewriteVersion {
    @Attribute(.unique) var id: UUID
    var content: String
    var createdAt: Date
    var updatedAt: Date
    var model: String
    var sourceRevision: Int
    var sourceHash: String
    var generationNumber: Int
    var originRawValue: String
    var record: NoteRecord?

    init(
        id: UUID = UUID(),
        content: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        model: String,
        sourceRevision: Int,
        sourceHash: String,
        generationNumber: Int,
        originRawValue: String = VersionOrigin.generated.rawValue,
        record: NoteRecord? = nil
    ) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.model = model
        self.sourceRevision = sourceRevision
        self.sourceHash = sourceHash
        self.generationNumber = generationNumber
        self.originRawValue = originRawValue
        self.record = record
    }

    var origin: VersionOrigin {
        VersionOrigin(rawValue: originRawValue) ?? .generated
    }
}

enum VersionOrigin: String, Codable {
    case generated
    case restored
}
