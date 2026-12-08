import Foundation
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
        _ = try await whisper.run([
            "-m", model.path, "-f", wav.path, "-l", language, "-oj", "-of", outputBase.path, "-np", "-pp",
        ], onErrorLine: { line in
            if let fraction = WhisperProgress.fraction(fromLine: line) { progress(fraction) }
        })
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
