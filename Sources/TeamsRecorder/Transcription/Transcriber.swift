import Foundation
import OSLog
import TeamsRecorderCore

/// Turns one audio track into timed text.
protocol Transcriber {
    /// `progress` gets the fraction of this audio file that is done, when the engine reports it.
    /// `language` is a whisper language code such as "nl", or "auto".
    func transcribe(_ audio: URL, language: String, workDirectory: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment]
}

/// Runs whisper.cpp (`whisper-cli`) on this Mac.
struct WhisperCppTranscriber: Transcriber {
    let model: URL
    let converter: AudioConverter
    let whisper: ExternalTool

    init(model: URL, converter: AudioConverter) throws {
        self.model = model
        self.converter = converter
        whisper = try ExternalTool.find("whisper-cli", brewPackage: "whisper-cpp")
    }

    func transcribe(_ audio: URL, language: String, workDirectory: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment] {
        let wav = workDirectory.appendingPathComponent("input.wav")
        try await converter.convertToWhisperWav(audio, output: wav)

        let outputBase = workDirectory.appendingPathComponent("output")
        let vadModel = await VADModel.ensure(next: model)
        let onErrorLine: @Sendable (String) -> Void = { line in
            if let fraction = WhisperProgress.fraction(fromLine: line) { progress(fraction) }
        }
        do {
            _ = try await whisper.run(WhisperArguments.transcribe(
                model: model, wav: wav, language: language, outputBase: outputBase, vadModel: vadModel
            ), onErrorLine: onErrorLine)
        } catch where vadModel != nil {
            // An older whisper.cpp without VAD stops at --vad: run again without it.
            _ = try await whisper.run(WhisperArguments.transcribe(
                model: model, wav: wav, language: language, outputBase: outputBase, vadModel: nil
            ), onErrorLine: onErrorLine)
        }
        return try TranscriptionResponseParser.parseWhisperCpp(Data(contentsOf: outputBase.appendingPathExtension("json")))
    }
}

/// Calls an OpenAI-compatible `/audio/transcriptions` endpoint, such as OpenRouter or OpenAI.
struct RemoteTranscriber: Transcriber {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    let baseURL: URL
    let model: String
    let apiKey: String
    let converter: AudioConverter

    func transcribe(_ audio: URL, language: String, workDirectory: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment] {
        let chunks = try await converter.splitForUpload(audio, into: workDirectory)
        var segments: [RawSegment] = []
        for (index, chunk) in chunks.enumerated() {
            let chunkSegments = try await transcribeChunk(chunk.file, language: language)
            segments += chunkSegments.map { $0.shifted(by: chunk.offset) }
            progress(Double(index + 1) / Double(chunks.count))
        }
        return segments
    }

    private func transcribeChunk(_ file: URL, language: String) async throws -> [RawSegment] {
        var fields = ["model": model, "response_format": "verbose_json"]
        if language != TranscriptionLanguage.automatic.rawValue { fields["language"] = language }

        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: baseURL.appendingPathComponent("audio/transcriptions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 300
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = try MultipartBody.make(boundary: boundary, fields: fields, file: file, mimeType: "audio/mpeg")

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let body = String(decoding: data.prefix(500), as: UTF8.self)
            throw Failure(message: String(localized: "Transcriptie-API gaf HTTP \(status): \(body)"))
        }
        return try TranscriptionResponseParser.parseOpenAI(data, chunkDuration: AudioConverter.remoteChunkSeconds)
    }
}

enum MultipartBody {
    static func make(boundary: String, fields: [String: String], file: URL, mimeType: String) throws -> Data {
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }

        for (name, value) in fields.sorted(by: { $0.key < $1.key }) {
            append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n")
        }
        append("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file.lastPathComponent)\"\r\n")
        append("Content-Type: \(mimeType)\r\n\r\n")
        body.append(try Data(contentsOf: file))
        append("\r\n--\(boundary)--\r\n")
        return body
    }
}

/// The Silero VAD model next to the whisper models, downloaded once on first use.
enum VADModel {
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "transcription")

    /// The model file, or nil when it is missing and cannot be downloaded: whisper then runs without VAD.
    static func ensure(next whisperModel: URL) async -> URL? {
        let destination = whisperModel.deletingLastPathComponent().appendingPathComponent(WhisperArguments.vadModelFileName)
        if FileManager.default.fileExists(atPath: destination.path) { return destination }
        do {
            let (temporary, response) = try await URLSession.shared.download(from: WhisperArguments.vadModelURL)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                logger.warning("VAD model download failed with status \((response as? HTTPURLResponse)?.statusCode ?? 0, privacy: .public)")
                return nil
            }
            try? FileManager.default.removeItem(at: destination)
            try FileManager.default.moveItem(at: temporary, to: destination)
            return destination
        } catch {
            logger.warning("VAD model download failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
