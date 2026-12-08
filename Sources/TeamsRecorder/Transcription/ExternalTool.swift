import Foundation

/// Runs a command line tool installed with Homebrew (ffmpeg, whisper-cli).
struct ExternalTool {
    struct Failure: LocalizedError {
        let tool: String
        let message: String
        var errorDescription: String? { "\(tool): \(message)" }
    }

    static let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin"]

    let name: String
    let executable: URL

    /// Finds the tool, or explains how to install it.
    static func find(_ name: String, brewPackage: String) throws -> ExternalTool {
        for directory in searchPaths {
            let url = URL(fileURLWithPath: directory).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: url.path) {
                return ExternalTool(name: name, executable: url)
            }
        }
        throw Failure(tool: name, message: String(localized: "niet gevonden. Installeer het met: brew install \(brewPackage)"))
    }

    /// What a tool wrote to stdout and stderr.
    struct Output {
        let standardOutput: Data
        let standardError: Data
    }

    /// Runs the tool and returns its standard output. Throws with the error output when it fails.
    /// `onErrorLine` gets each line on stderr while the tool runs, for progress.
    func run(_ arguments: [String], onErrorLine: (@Sendable (String) -> Void)? = nil) async throws -> Data {
        try await runCapturingBoth(arguments, onErrorLine: onErrorLine).standardOutput
    }

    /// Runs the tool and returns both outputs, for tools that report results on stderr.
    func runCapturingBoth(_ arguments: [String], onErrorLine: (@Sendable (String) -> Void)? = nil) async throws -> Output {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors
            let collected = ErrorCollector()
            // Read stdout while the tool runs: a full pipe (64 KB) blocks the tool, and it would wait for us forever.
            let collectedOutput = ErrorCollector()
            output.fileHandleForReading.readabilityHandler = { handle in
                collectedOutput.append(handle.availableData)
            }
            errors.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                collected.append(data)
                guard let onErrorLine else { return }
                String(decoding: data, as: UTF8.self).split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                    .forEach { onErrorLine(String($0)) }
            }

            process.terminationHandler = { process in
                output.fileHandleForReading.readabilityHandler = nil
                let outputData = collectedOutput.data + output.fileHandleForReading.readDataToEndOfFile()
                errors.fileHandleForReading.readabilityHandler = nil
                let errorData = collected.data + errors.fileHandleForReading.readDataToEndOfFile()
                if process.terminationStatus == 0 {
                    continuation.resume(returning: Output(standardOutput: outputData, standardError: errorData))
                } else {
                    let message = String(decoding: errorData, as: UTF8.self)
                        .split(separator: "\n").suffix(3).joined(separator: " ")
                    continuation.resume(throwing: Failure(tool: name, message: "exit \(process.terminationStatus): \(message)"))
                }
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

/// Keeps what a tool wrote while a handler reads it.
private final class ErrorCollector: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = Data()

    func append(_ data: Data) {
        lock.lock(); stored.append(data); lock.unlock()
    }

    var data: Data {
        lock.lock(); defer { lock.unlock() }
        return stored
    }
}
