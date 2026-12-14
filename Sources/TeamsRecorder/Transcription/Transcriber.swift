import AVFoundation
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
        let vadModel = await VADModel.ensure(next: model)
        if let vadModel, let speechTool = try? ExternalTool.find("whisper-vad-speech-segments", brewPackage: "whisper-cpp") {
            do {
                return try await transcribeInBlocks(wav, vadModel: vadModel, speechTool: speechTool, language: language,
                                                    workDirectory: workDirectory, progress: progress)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                Self.logger.warning("Speech blocks failed, using whisper's own VAD: \(error.localizedDescription, privacy: .public)")
            }
        }
        return try await transcribeWhole(wav, vadModel: vadModel, language: language, workDirectory: workDirectory, progress: progress)
    }

    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "transcription")

    /// Finds the speech with Silero, cuts it into blocks and transcribes them in one run, each at its real time.
    private func transcribeInBlocks(_ wav: URL, vadModel: URL, speechTool: ExternalTool, language: String,
                                    workDirectory: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment] {
        let output = try await speechTool.runCapturingBoth(WhisperArguments.speechSegments(vadModel: vadModel, wav: wav))
        let audio = try AVAudioFile(forReading: wav)
        let duration = Double(audio.length) / audio.processingFormat.sampleRate
        let blocks = SpeechBlocks.blocks(from: SpeechBlocks.speech(inVADOutput: String(decoding: output.standardError, as: UTF8.self)), duration: duration)
        guard !blocks.isEmpty else { return [] }

        let folder = workDirectory.appendingPathComponent("blocks", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = try blocks.enumerated().map { index, block in
            let file = folder.appendingPathComponent(String(format: "block-%04d.wav", index))
            try WavSlicer.write(audio, from: block.start, to: block.end, into: file)
            return file
        }

        let tracker = BlockProgressTracker(blocks: blocks, report: progress)
        _ = try await whisper.run(WhisperArguments.transcribe(model: model, blocks: files, language: language)) { line in
            if WhisperProgress.startsFile(line: line) { tracker.fileStarted() }
            if let fraction = WhisperProgress.fraction(fromLine: line) { tracker.update(fraction) }
        }
        return try zip(blocks, files).flatMap { block, file in
            let json = URL(fileURLWithPath: file.path + ".json")
            return SpeechBlocks.placed(try TranscriptionResponseParser.parseWhisperCpp(Data(contentsOf: json)), in: block)
        }
    }

    /// The whole file with whisper's own VAD: when the speech tool or the VAD model is missing.
    private func transcribeWhole(_ wav: URL, vadModel: URL?, language: String, workDirectory: URL,
                                 progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment] {
        let outputBase = workDirectory.appendingPathComponent("output")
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

/// Keeps the progress over blocks between stderr lines, which arrive on another thread.
private final class BlockProgressTracker: @unchecked Sendable {
    private let lock = NSLock()
    private var progress: BlockProgress
    private let report: @Sendable (Double) -> Void

    init(blocks: [SpeechBlocks.Block], report: @escaping @Sendable (Double) -> Void) {
        progress = BlockProgress(blocks: blocks)
        self.report = report
    }

    func fileStarted() {
        lock.lock()
        let fraction = progress.fileStarted()
        lock.unlock()
        report(fraction)
    }

    func update(_ blockFraction: Double) {
        lock.lock()
        let fraction = progress.update(blockFraction: blockFraction)
        lock.unlock()
        report(fraction)
    }
}

/// Writes a stretch of a 16 kHz mono WAV as its own file.
enum WavSlicer {
    static func write(_ audio: AVAudioFile, from start: TimeInterval, to end: TimeInterval, into file: URL) throws {
        let rate = audio.processingFormat.sampleRate
        let first = AVAudioFramePosition(start * rate)
        let count = AVAudioFrameCount(max(0, min(audio.length, AVAudioFramePosition(end * rate)) - first))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: max(count, 1)) else { return }
        audio.framePosition = first
        try audio.read(into: buffer, frameCount: count)
        let output = try AVAudioFile(forWriting: file, settings: audio.fileFormat.settings,
                                     commonFormat: audio.processingFormat.commonFormat, interleaved: audio.processingFormat.isInterleaved)
        try output.write(from: buffer)
    }
}

/// Calls an OpenAI-compatible `/audio/transcriptions` endpoint, such as OpenRouter or OpenAI.
struct RemoteTranscriber: Transcriber {
    struct Failure: LocalizedError, UserMessage {
        let message: String
        var errorDescription: String? { message }
        var userMessage: String? { message }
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
            // The body only classifies the failure; it is never shown or logged.
            throw ChatRequestError(status: status, body: String(decoding: data.prefix(500), as: UTF8.self))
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
