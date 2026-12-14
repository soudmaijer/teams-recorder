import Foundation
import TeamsRecorderCore

/// Runs a command line tool installed with Homebrew (ffmpeg, whisper-cli).
struct ExternalTool {
    typealias Failure = ExternalToolFailure

    static let searchPaths = ["/opt/homebrew/bin", "/usr/local/bin"]

    let name: String
    let executable: URL
    let brewPackage: String

    /// Finds the tool, or explains how to install it.
    static func find(_ name: String, brewPackage: String) throws -> ExternalTool {
        for directory in searchPaths {
            let url = URL(fileURLWithPath: directory).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: url.path) {
                return ExternalTool(name: name, executable: url, brewPackage: brewPackage)
            }
        }
        throw Failure(tool: name, kind: .missing, brewPackage: brewPackage)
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
        let name = self.name
        let executable = self.executable
        let brewPackage = self.brewPackage
        // The Cellar path names the Homebrew package (whisper-cli lives in whisper.cpp).
        let resolvedPath = executable.resolvingSymlinksInPath().path
        return try await withCheckedThrowingContinuation { continuation in
            // Run and drain off the calling thread: both pipes are read to EOF before the result is formed,
            // so a full 64 KB pipe never blocks the tool and no final chunk is lost to a handler race.
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = executable
                process.arguments = arguments
                let output = Pipe()
                let errors = Pipe()
                process.standardOutput = output
                process.standardError = errors

                do {
                    try process.run()
                } catch {
                    return continuation.resume(throwing: error)
                }

                let group = DispatchGroup()
                let readQueue = DispatchQueue(label: "ExternalTool.read", attributes: .concurrent)
                let outputData = LockedData()
                let errorData = LockedData()
                group.enter()
                readQueue.async {
                    outputData.set(output.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }
                group.enter()
                readQueue.async {
                    errorData.set(Self.drainStderr(errors.fileHandleForReading, onErrorLine: onErrorLine))
                    group.leave()
                }
                process.waitUntilExit()
                group.wait()

                let out = outputData.value, err = errorData.value
                if process.terminationStatus == 0 {
                    continuation.resume(returning: Output(standardOutput: out, standardError: err))
                } else {
                    let message = String(decoding: err, as: UTF8.self).split(separator: "\n").suffix(3).joined(separator: " ")
                    continuation.resume(throwing: Failure(tool: name, kind: .failed("exit \(process.terminationStatus): \(message)"), brewPackage: brewPackage, executablePath: resolvedPath))
                }
            }
        }
    }

    /// Reads stderr to EOF and reports whole lines, carrying a line split across reads to the next chunk.
    private static func drainStderr(_ handle: FileHandle, onErrorLine: (@Sendable (String) -> Void)?) -> Data {
        var all = Data()
        var pending = ""
        while true {
            let chunk = handle.availableData
            if chunk.isEmpty { break }
            all.append(chunk)
            guard let onErrorLine else { continue }
            pending += String(decoding: chunk, as: UTF8.self)
            let parts = pending.split(omittingEmptySubsequences: false, whereSeparator: { $0 == "\n" || $0 == "\r" })
            for line in parts.dropLast() where !line.isEmpty { onErrorLine(String(line)) }
            pending = String(parts.last ?? "")
        }
        if let onErrorLine, !pending.isEmpty { onErrorLine(pending) }
        return all
    }
}

/// A Data set once on a reader thread and read after the group completes.
private final class LockedData: @unchecked Sendable {
    private let lock = NSLock()
    private var stored = Data()
    func set(_ data: Data) { lock.lock(); stored = data; lock.unlock() }
    var value: Data { lock.lock(); defer { lock.unlock() }; return stored }
}
