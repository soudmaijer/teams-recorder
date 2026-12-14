import FluidAudio
import Foundation
import TeamsRecorderCore

/// Runs NVIDIA Parakeet TDT v3 on the Neural Engine via FluidAudio. 25 European languages,
/// detected automatically: the chosen language is not needed.
struct ParakeetTranscriber: Transcriber {
    func transcribe(_ audio: URL, language: String, workDirectory: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> [RawSegment] {
        let manager = try await ParakeetEngine.shared.manager()
        // Reported for audio longer than about 15 seconds.
        let updates = await manager.transcriptionProgressStream
        let watcher = Task {
            for try await fraction in updates { progress(fraction) }
        }
        defer { watcher.cancel() }
        // Reads and resamples the file itself, from disk for long recordings.
        var decoderState = TdtDecoderState.make()
        let result = try await manager.transcribe(audio, decoderState: &decoderState)
        let tokens = (result.tokenTimings ?? []).map {
            TimedToken(text: $0.token, start: $0.startTime, end: $0.endTime)
        }
        return TokenSegmenter.segments(from: tokens)
    }
}

/// Loads the Parakeet models once and keeps them in memory for the next transcription.
actor ParakeetEngine {
    static let shared = ParakeetEngine()
    static let version = AsrModelVersion.v3

    private var loaded: AsrManager?

    static var isDownloaded: Bool {
        AsrModels.modelsExist(at: AsrModels.defaultCacheDirectory(for: version), version: version)
    }

    /// The folder of this Parakeet version. Only a folder named after Parakeet: the speaker models next to it stay.
    static var modelFolder: URL? {
        let folder = AsrModels.defaultCacheDirectory(for: version)
        return folder.lastPathComponent.lowercased().hasPrefix("parakeet") ? folder : nil
    }

    static func download() async throws {
        _ = try await AsrModels.download(version: version)
    }

    func manager() async throws -> AsrManager {
        if let loaded { return loaded }
        let models = try await AsrModels.downloadAndLoad(version: Self.version)
        let manager = AsrManager(config: .default)
        try await manager.loadModels(models)
        loaded = manager
        return manager
    }
}
