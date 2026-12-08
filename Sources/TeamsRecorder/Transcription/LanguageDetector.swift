import AVFoundation
import Foundation
import OSLog
import TeamsRecorderCore

/// Tells which language a track speaks, with whisper.cpp on its densest 30 seconds of speech.
struct LanguageDetector {
    private static let blockSeconds = 0.1
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "transcription")

    let model: URL
    let converter: AudioConverter
    let whisper: ExternalTool

    init(model: URL, converter: AudioConverter) throws {
        self.model = model
        self.converter = converter
        whisper = try ExternalTool.find("whisper-cli", brewPackage: "whisper-cpp")
    }

    /// Nil when the track has too little speech or the detection fails: the caller then lets whisper detect it per segment.
    func detect(_ audio: URL, workDirectory: URL) async -> DetectedLanguage? {
        do {
            let wav = workDirectory.appendingPathComponent("detect.wav")
            try await converter.convertToWhisperWav(audio, output: wav)
            let loudness = try AudioLoudness.blocks(of: AVAudioFile(forReading: wav), blockSeconds: Self.blockSeconds)
            guard let window = SpeechWindow.densest(blockLoudness: loudness, blockSeconds: Self.blockSeconds) else {
                logger.notice("Language detection: too little speech")
                return nil
            }
            let output = try await whisper.runCapturingBoth(
                WhisperLanguageDetection.arguments(model: model.path, wav: wav.path, window: window)
            )
            let detected = WhisperLanguageDetection.parse(
                String(decoding: output.standardError + output.standardOutput, as: UTF8.self)
            )
            logger.notice("Language detection at \(window.lowerBound, format: .fixed(precision: 1)) s: \(detected.map { "\($0.code) \($0.probability)" } ?? "none", privacy: .public)")
            return detected
        } catch {
            logger.error("Language detection failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }
}
