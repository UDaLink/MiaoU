import Foundation

struct RewriteCompletion {
    let model: String
    let finishReason: String
    let usage: TokenUsage?
}

struct TokenUsage: Decodable, Equatable {
    let promptTokens: Int?
    let completionTokens: Int?
    let totalTokens: Int?
}

struct HealthStatus: Decodable, Equatable {
    let status: String
    let provider: String
    let model: String
}

@MainActor
protocol RewriteClient: AnyObject {
    func streamRewrite(
        text: String,
        requestID: UUID,
        systemPrompt: String?,
        onDelta: @escaping (String) -> Void
    ) async throws -> RewriteCompletion
}

struct SystemPromptDocument: Decodable, Equatable {
    let prompt: String
    let maxCharacters: Int
}

@MainActor
final class MiaoURewriteClient: RewriteClient {
    private let baseURL: URL
    private let session: URLSession

    init(baseURL: URL, session: URLSession = .shared) {
        self.baseURL = baseURL
        self.session = session
    }

    func streamRewrite(
        text: String,
        requestID: UUID,
        systemPrompt: String?,
        onDelta: @escaping (String) -> Void
    ) async throws -> RewriteCompletion {
        var request = URLRequest(url: baseURL.appendingPathComponent("v1/rewrites"))
        request.httpMethod = "POST"
        request.timeoutInterval = 190
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(RewriteRequest(
            text: text,
            clientRequestId: requestID.uuidString,
            systemPrompt: systemPrompt
        ))

        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw MiaoUError.transport("后端返回了无法识别的响应。")
            }
            guard http.statusCode == 200 else {
                var responseText = ""
                for try await line in bytes.lines {
                    responseText += line
                    if responseText.count > 16_384 { break }
                }
                throw Self.httpError(status: http.statusCode, body: responseText)
            }

            var parser = SSEEventAccumulator()
            for try await rawLine in bytes.lines {
                if Task.isCancelled { throw CancellationError() }
                if let event = parser.ingest(rawLine),
                   let completion = try Self.processEvent(event.name, data: event.data, onDelta: onDelta) {
                    return completion
                }
            }

            if let event = parser.finish(),
               let completion = try Self.processEvent(event.name, data: event.data, onDelta: onDelta) {
                return completion
            }
            throw MiaoUError.incompleteStream
        } catch let error as MiaoUError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw MiaoUError.transport("生成服务还没有就绪，请稍等片刻或到设置里检查。")
        } catch {
            throw MiaoUError.transport("生成连接异常，请稍后重试。")
        }
    }

    func fetchSystemPrompt() async throws -> SystemPromptDocument {
        let url = baseURL.appendingPathComponent("v1/system-prompt")
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw MiaoUError.transport("无法读取默认系统提示词。")
            }
            return try JSONDecoder().decode(SystemPromptDocument.self, from: data)
        } catch let error as MiaoUError {
            throw error
        } catch {
            throw MiaoUError.transport("无法读取默认系统提示词。")
        }
    }

    func checkHealth() async throws -> HealthStatus {
        let url = baseURL.appendingPathComponent("health")
        do {
            let (data, response) = try await session.data(from: url)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw MiaoUError.transport("后端健康检查失败。")
            }
            return try JSONDecoder().decode(HealthStatus.self, from: data)
        } catch let error as MiaoUError {
            throw error
        } catch {
            throw MiaoUError.transport("生成服务还没有就绪，请稍等片刻或到设置里检查。")
        }
    }

    private static func processEvent(
        _ name: String,
        data: String,
        onDelta: (String) -> Void
    ) throws -> RewriteCompletion? {
        let jsonData = Data(data.utf8)
        do {
            switch name {
            case "delta":
                let payload = try JSONDecoder().decode(DeltaPayload.self, from: jsonData)
                onDelta(payload.text)
            case "done":
                let payload = try JSONDecoder().decode(DonePayload.self, from: jsonData)
                guard payload.finishReason == "stop" else {
                    throw MiaoUError.server(code: "MODEL_STOPPED_EARLY", message: "模型未能完整生成妙语，请重试。")
                }
                return RewriteCompletion(model: payload.model, finishReason: payload.finishReason, usage: payload.usage)
            case "error":
                let payload = try JSONDecoder().decode(ErrorEnvelope.self, from: jsonData)
                throw MiaoUError.server(code: payload.code, message: payload.message)
            default:
                break
            }
        } catch let error as MiaoUError {
            throw error
        } catch {
            throw MiaoUError.server(code: "INVALID_STREAM_EVENT", message: "无法解析后端 \(name) 事件。")
        }
        return nil
    }

    private static func httpError(status: Int, body: String) -> MiaoUError {
        if let data = body.data(using: .utf8),
           let envelope = try? JSONDecoder().decode(HTTPErrorEnvelope.self, from: data) {
            return .server(code: envelope.error.code, message: envelope.error.message)
        }
        return .server(code: "HTTP_\(status)", message: "后端返回异常（HTTP \(status)），请检查服务日志。")
    }
}

enum BackendURL {
    static func parse(_ string: String) throws -> URL {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme,
              ["http", "https"].contains(scheme),
              url.host != nil else {
            throw MiaoUError.invalidBackendURL
        }
        return url
    }
}

private struct RewriteRequest: Encodable {
    let text: String
    let clientRequestId: String
    let systemPrompt: String?
}

private struct DeltaPayload: Decodable {
    let text: String
}

private struct DonePayload: Decodable {
    let model: String
    let finishReason: String
    let usage: TokenUsage?
}

private struct ErrorEnvelope: Decodable {
    let code: String
    let message: String
}

private struct HTTPErrorEnvelope: Decodable {
    let error: ErrorEnvelope
}
