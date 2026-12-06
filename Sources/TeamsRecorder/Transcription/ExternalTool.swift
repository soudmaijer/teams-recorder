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

    /// Runs the tool and returns its standard output. Throws with the error output when it fails.
    func run(_ arguments: [String]) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            let output = Pipe()
            let errors = Pipe()
            process.standardOutput = output
            process.standardError = errors

            process.terminationHandler = { process in
                let outputData = output.fileHandleForReading.readDataToEndOfFile()
                let errorData = errors.fileHandleForReading.readDataToEndOfFile()
                if process.terminationStatus == 0 {
                    continuation.resume(returning: outputData)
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
