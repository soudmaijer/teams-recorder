import AppKit
import Darwin
import OSLog
import TeamsRecorderCore

/// Runs llama-server for a downloaded chat model while summaries are made.
/// Starts on first use, and stops after 5 minutes without use to give the memory back.
@MainActor
final class LlamaServer {
    private var process: Process?
    private var runningModelID: String?
    private var runningContextSize = 0
    private var port = 0
    private var idleTimer: Timer?
    private let idleTimeout: TimeInterval = 5 * 60
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "llama-server")

    init() {
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    /// The base URL of a server that runs `model`, started when needed.
    /// A larger context than the default is only used for a long transcript; the server restarts to change it.
    func baseURL(for model: LocalChatModel, file: URL, contextSize: Int) async throws -> URL {
        idleTimer?.invalidate()
        if runningModelID != model.id || runningContextSize != contextSize || process?.isRunning != true {
            stop()
            try await start(model, file: file, contextSize: contextSize)
        }
        // No idle countdown while a summary runs: it can take longer than the timeout. `finishedRequest` starts it.
        return URL(string: "http://127.0.0.1:\(port)/v1")!
    }

    /// Restarts the idle countdown after a request has finished.
    func finishedRequest() {
        scheduleIdleStop()
    }

    private func start(_ model: LocalChatModel, file: URL, contextSize: Int) async throws {
        let executable = try ExternalTool.find("llama-server", brewPackage: "llama.cpp").executable
        port = try Self.freePort()
        let process = Process()
        process.executableURL = executable
        // Thinking is off: it makes a summary much slower and the answer is not better for this task.
        var arguments = [
            "-m", file.path, "--host", "127.0.0.1", "--port", String(port),
            "-c", String(contextSize), "-ngl", "999", "--reasoning-budget", "0", "--no-webui",
        ]
        // A larger context gets a q8_0 cache: about half the memory of f16 (measured), with no noticeable loss.
        if contextSize > ContextPlanner.defaultContextSize {
            arguments += ["--cache-type-k", "q8_0", "--cache-type-v", "q8_0"]
        }
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        self.process = process
        runningModelID = model.id
        runningContextSize = contextSize
        logger.notice("Started llama-server for \(model.id, privacy: .public) on port \(self.port) with context \(contextSize)")
        try await waitUntilReady(process)
    }

    /// Loading a model takes a few seconds up to a minute: poll /health until it answers 200.
    private func waitUntilReady(_ process: Process) async throws {
        let health = URL(string: "http://127.0.0.1:\(port)/health")!
        for _ in 0..<240 {
            guard process.isRunning else {
                stop()
                throw ExternalTool.Failure(tool: "llama-server", kind: .failed(String(localized: "llama-server stopte tijdens het laden van het model")), brewPackage: "llama.cpp", userMessage: String(localized: "llama-server stopte tijdens het laden van het model"))
            }
            if let (_, response) = try? await URLSession.shared.data(from: health),
               (response as? HTTPURLResponse)?.statusCode == 200 {
                return
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        stop()
        throw ExternalTool.Failure(tool: "llama-server", kind: .failed(String(localized: "Het model laadde niet binnen 2 minuten")), brewPackage: "llama.cpp", userMessage: String(localized: "Het model laadde niet binnen 2 minuten"))
    }

    private func scheduleIdleStop() {
        idleTimer?.invalidate()
        idleTimer = Timer.scheduledTimer(withTimeInterval: idleTimeout, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.stop() }
        }
    }

    func stop() {
        idleTimer?.invalidate()
        idleTimer = nil
        if let process, process.isRunning {
            process.terminate()
            logger.notice("Stopped llama-server")
        }
        process = nil
        runningModelID = nil
    }

    /// Asks the system for a free TCP port on localhost.
    private static func freePort() throws -> Int {
        let socketFD = socket(AF_INET, SOCK_STREAM, 0)
        guard socketFD >= 0 else { throw ExternalTool.Failure(tool: "llama-server", kind: .failed(String(localized: "Geen vrije poort gevonden")), brewPackage: "llama.cpp", userMessage: String(localized: "Geen vrije poort gevonden")) }
        defer { close(socketFD) }
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = inet_addr("127.0.0.1")
        address.sin_port = 0
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        let bound = withUnsafeMutablePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(socketFD, $0, length) == 0 && getsockname(socketFD, $0, &length) == 0
            }
        }
        guard bound else { throw ExternalTool.Failure(tool: "llama-server", kind: .failed(String(localized: "Geen vrije poort gevonden")), brewPackage: "llama.cpp", userMessage: String(localized: "Geen vrije poort gevonden")) }
        return Int(UInt16(bigEndian: address.sin_port))
    }
}
