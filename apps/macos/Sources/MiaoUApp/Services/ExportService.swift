import AppKit
import UniformTypeIdentifiers

@MainActor
enum ExportService {
    static func copy(_ content: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(content, forType: .string)
    }

    static func export(content: String, title: String, format: ExportFormat) throws {
        let panel = NSSavePanel()
        panel.title = "导出妙语"
        panel.prompt = "导出"
        panel.nameFieldStringValue = "\(title.fileSystemSafeTitle).\(format.fileExtension)"
        panel.allowedContentTypes = [format.contentType]
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url else { return }
        try write(content, to: url)
    }

    static func write(_ content: String, to url: URL) throws {
        try content.write(to: url, atomically: true, encoding: .utf8)
    }
}

enum ExportFormat: String, CaseIterable {
    case markdown
    case plainText

    var title: String {
        switch self {
        case .markdown: return "Markdown"
        case .plainText: return "纯文本（TXT）"
        }
    }

    var fileExtension: String {
        switch self {
        case .markdown: return "md"
        case .plainText: return "txt"
        }
    }

    var contentType: UTType {
        UTType(filenameExtension: fileExtension) ?? .plainText
    }
}
