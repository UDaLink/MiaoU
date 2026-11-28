import AppKit
import Combine
import Foundation

enum BackendStatus: Equatable {
    case idle
    case starting
    case running(URL)
    case needsKey
    case failed(String)

    var isRunning: Bool {
        if case .running = self { return true }
        return false
    }

    var baseURL: URL? {
        if case .running(let url) = self { return url }
        return nil
    }
}

/// Runs the bundled rewrite service as a child process of the app.
/// The service ships inside the app bundle, so the user never starts it by hand,
/// and it is stopped automatically when the app quits.
@MainActor
final class BackendManager: ObservableObject {
    static let keyService = "com.miaou.app.deepseek"
    static let keyAccount = "api-key"

    @Published private(set) var status: BackendStatus = .idle
    @Published private(set) var hasAPIKey: Bool

    private let bundle: Bundle
    private let secrets: SecretStoring
    private let fileManager: FileManager
    private var process: Process?
    private var logHandle: FileHandle?
    private var cancellables: Set<AnyCancellable> = []
    private let preferredPort: UInt16 = 47821

    init(
        bundle: Bundle = .main,
        secrets: SecretStoring = KeychainSecretStore(),
        fileManager: FileManager = .default
    ) {
        self.bundle = bundle
        self.secrets = secrets
        self.fileManager = fileManager
        self.hasAPIKey = secrets.read(service: Self.keyService, account: Self.keyAccount) != nil

        NotificationCenter.default
            .publisher(for: NSApplication.willTerminateNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.terminateProcess()
                }
            }
            .store(in: &cancellables)
    }

    var isBundledServiceAvailable: Bool {
        guard let node = bundledNodeURL, let script = bundledScriptURL else { return false }
        return fileManager.isExecutableFile(atPath: node.path)
            && fileManager.fileExists(atPath: script.path)
    }

    var currentAPIKey: String {
        secrets.read(service: Self.keyService, account: Self.keyAccount) ?? ""
    }

    // MARK: - Lifecycle

    func start() async {
        guard isBundledServiceAvailable else {
            status = .failed("这个版本没有内置生成服务，请使用完整的妙语 App。")
            return
        }
        guard let key = secrets.read(service: Self.keyService, account: Self.keyAccount) else {
            hasAPIKey = false
            status = .needsKey
            return
        }
        hasAPIKey = true
        await launch(apiKey: key)
    }

    func restartIfRunning() async {
        guard status.isRunning else { return }
        await start()
    }

    @discardableResult
    func saveKey(_ rawValue: String) async throws -> URL {
        let key = rawValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard key.hasPrefix("sk-"), key.count >= 24 else { throw MiaoUError.invalidAPIKey }
        guard secrets.save(key, service: Self.keyService, account: Self.keyAccount) else {
            throw MiaoUError.keychainUnavailable
        }
        hasAPIKey = true
        await launch(apiKey: key)
        guard let url = status.baseURL else {
            if case .failed(let message) = status {
                throw MiaoUError.backendUnavailable(message)
            }
            throw MiaoUError.backendUnavailable("生成服务未能启动，请稍后重试。")
        }
        return url
    }

    func forgetKey() {
        secrets.remove(service: Self.keyService, account: Self.keyAccount)
        hasAPIKey = false
        terminateProcess()
        status = .needsKey
    }

    func shutdown() {
        terminateProcess()
        if status.isRunning || status == .starting {
            status = .idle
        }
    }

    // MARK: - Process

    private var backendDirectory: URL? {
        bundle.resourceURL?.appendingPathComponent("backend", isDirectory: true)
    }

    private var bundledNodeURL: URL? {
        backendDirectory?.appendingPathComponent("node")
    }

    private var bundledScriptURL: URL? {
        backendDirectory?.appendingPathComponent("server.cjs")
    }

    private func launch(apiKey: String) async {
        terminateProcess()
        status = .starting

        guard let node = bundledNodeURL, let script = bundledScriptURL, let directory = backendDirectory else {
            status = .failed("内置生成服务缺失。")
            return
        }
        guard let port = LocalPortPicker.firstAvailable(startingAt: preferredPort) else {
            status = .failed("本机暂时没有可用的端口。")
            return
        }

        let process = Process()
        process.executableURL = node
        process.arguments = [script.lastPathComponent]
        process.currentDirectoryURL = directory

        var environment = ProcessInfo.processInfo.environment
        environment["PORT"] = String(port)
        environment["HOST"] = "127.0.0.1"
        environment["MODEL_PROVIDER"] = "deepseek"
        environment["DEEPSEEK_API_KEY"] = apiKey
        environment["MIAOU_PARENT_GUARD"] = "1"
        environment["NODE_NO_WARNINGS"] = "1"
        process.environment = environment

        // Keeping an open stdin pipe lets the service notice when the app dies
        // and exit instead of staying around as an orphan process.
        process.standardInput = Pipe()

        if let handle = prepareLogHandle() {
            process.standardOutput = handle
            process.standardError = handle
        }

        do {
            try process.run()
        } catch {
            status = .failed("生成服务启动失败：\(error.localizedDescription)")
            return
        }
        self.process = process

        let baseURL = URL(string: "http://127.0.0.1:\(port)")!
        if await waitForHealthy(baseURL: baseURL) {
            status = .running(baseURL)
        } else {
            terminateProcess()
            status = .failed("生成服务没能在本机启动，请重试。")
        }
    }

    private func terminateProcess() {
        if let process {
            if process.isRunning { process.terminate() }
        }
        process = nil
        logHandle?.closeFile()
        logHandle = nil
    }

    private func waitForHealthy(baseURL: URL, timeout: TimeInterval = 20) async -> Bool {
        let healthURL = baseURL.appendingPathComponent("health")
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if Task.isCancelled { return false }
            if process?.isRunning == false { return false }
            if let (data, response) = try? await URLSession.shared.data(from: healthURL),
               let http = response as? HTTPURLResponse,
               http.statusCode == 200,
               let health = try? JSONDecoder().decode(HealthStatus.self, from: data),
               health.status == "ok" {
                return true
            }
            try? await Task.sleep(nanoseconds: 150_000_000)
        }
        return false
    }

    private func prepareLogHandle() -> FileHandle? {
        let logsDirectory = fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/MiaoU/logs", isDirectory: true)
        try? fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
        let logURL = logsDirectory.appendingPathComponent("service.log")

        if let attributes = try? fileManager.attributesOfItem(atPath: logURL.path),
           let size = attributes[.size] as? NSNumber,
           size.intValue > 1_000_000 {
            try? fileManager.removeItem(at: logURL)
        }
        if !fileManager.fileExists(atPath: logURL.path) {
            fileManager.createFile(atPath: logURL.path, contents: nil)
        }
        guard let handle = try? FileHandle(forWritingTo: logURL) else { return nil }
        handle.seekToEndOfFile()
        logHandle = handle
        return handle
    }
}

enum LocalPortPicker {
    static func isAvailable(_ port: UInt16) -> Bool {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        guard descriptor >= 0 else { return false }
        defer { close(descriptor) }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr = in_addr(s_addr: inet_addr("127.0.0.1"))

        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                bind(descriptor, sockaddrPointer, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        return result == 0
    }

    static func firstAvailable(startingAt base: UInt16, attempts: Int = 40) -> UInt16? {
        for offset in 0..<attempts {
            let candidate = Int(base) + offset
            guard candidate > 0, candidate < 65_535, let port = UInt16(exactly: candidate) else { continue }
            if isAvailable(port) { return port }
        }
        return nil
    }
}
