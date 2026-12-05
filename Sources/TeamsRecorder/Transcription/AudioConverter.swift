import Foundation

/// Converts recordings into the formats the transcription engines accept.
struct AudioConverter {
    /// Chunks for remote providers: well under the 25 MB upload limit and the provider's processing timeout.
    static let remoteChunkSeconds: TimeInterval = 300

    struct Chunk {
        let file: URL
        let offset: TimeInterval
    }

    let ffmpeg: ExternalTool

    init() throws {
        ffmpeg = try ExternalTool.find("ffmpeg", brewPackage: "ffmpeg")
    }

    /// 16 kHz mono WAV, the input format of whisper.cpp.
    func convertToWhisperWav(_ input: URL, output: URL) async throws {
        _ = try await ffmpeg.run(["-y", "-loglevel", "error", "-i", input.path, "-ar", "16000", "-ac", "1", "-c:a", "pcm_s16le", output.path])
    }

    /// Splits the audio into compressed mono MP3 chunks of `remoteChunkSeconds`, in order.
    func splitForUpload(_ input: URL, into directory: URL) async throws -> [Chunk] {
        let pattern = directory.appendingPathComponent("chunk-%03d.mp3").path
        _ = try await ffmpeg.run([
            "-y", "-loglevel", "error", "-i", input.path, "-ar", "16000", "-ac", "1", "-c:a", "libmp3lame", "-b:a", "48k",
            "-f", "segment", "-segment_time", String(Int(Self.remoteChunkSeconds)), pattern,
        ])
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("chunk-") }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        return files.enumerated().map { index, file in Chunk(file: file, offset: Double(index) * Self.remoteChunkSeconds) }
    }
}
