import Foundation
import CryptoKit

enum InputValidation {
    static let maximumCharacters = 30_000

    static func validate(_ text: String) throws {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw MiaoUError.invalidInput("先写下一些内容，再生成妙语。")
        }
        if text.count > maximumCharacters {
            throw MiaoUError.invalidInput("记录内容不能超过 \(maximumCharacters) 个字符，当前为 \(text.count) 个字符。")
        }
    }
}

extension String {
    var miaoSHA256: String {
        SHA256.hash(data: Data(utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    var fileSystemSafeTitle: String {
        let invalid = CharacterSet(charactersIn: "/:\\?%*|\"<>")
        let cleaned = components(separatedBy: invalid).joined(separator: "-")
        let result = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty ? "妙语" : String(result.prefix(80))
    }
}

enum MiaoUError: LocalizedError {
    case invalidInput(String)
    case invalidBackendURL
    case transport(String)
    case server(code: String, message: String)
    case incompleteStream
    case emptyResult
    case invalidAPIKey
    case keychainUnavailable
    case backendUnavailable(String)

    var errorDescription: String? {
        switch self {
        case .invalidInput(let message): return message
        case .invalidBackendURL: return "后端地址无效，请输入以 http:// 或 https:// 开头的地址。"
        case .transport(let message): return message
        case .server(_, let message): return message
        case .incompleteStream: return "连接在妙语完成前中断，请重试。"
        case .emptyResult: return "模型没有返回可保存的妙语，请重试。"
        case .invalidAPIKey: return "这段 Key 看起来不完整，请检查后重试。"
        case .keychainUnavailable: return "无法写入系统钥匙串，请稍后重试。"
        case .backendUnavailable(let message): return message
        }
    }
}
