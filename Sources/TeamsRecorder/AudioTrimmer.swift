import AVFoundation
import Foundation
import os
import TeamsRecorderCore

/// Cuts the silence at the start and end of a finished recording from both tracks.
enum AudioTrimmer {
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "trim")
    private static let blockSeconds = 0.1

    /// Rewrites the tracks without the silence at the start and end. Leaves them alone when there is
    /// little to cut, or when anything fails: a trim never costs audio.
    static func trim(_ files: [URL]) {
        let existing = files.filter { FileManager.default.fileExists(atPath: $0.path) }
        do {
            let readers = try existing.map { try AVAudioFile(forReading: $0) }
            guard !readers.isEmpty else { return }
            let spans = try readers.map { try soundSpan(of: $0) }
            let duration = readers.map { Double($0.length) / $0.processingFormat.sampleRate }.min() ?? 0
            guard let kept = SilenceTrim.keptRange(spans: spans, duration: duration) else {
                logger.notice("Nothing to trim")
                return
            }
            // Write all trimmed copies first, then replace: either every track is cut or none.
            let copies = try zip(existing, readers).map { url, reader in try trimmedCopy(of: reader, at: url, keeping: kept) }
            for (url, copy) in zip(existing, copies) {
                _ = try FileManager.default.replaceItemAt(url, withItemAt: copy)
            }
            logger.notice("Trimmed to \(kept.lowerBound, format: .fixed(precision: 1)) – \(kept.upperBound, format: .fixed(precision: 1)) of \(duration, format: .fixed(precision: 1)) s")
        } catch {
            logger.error("Trimming failed, keeping the audio as it is: \(error.localizedDescription, privacy: .public)")
        }
    }

    private static func soundSpan(of file: AVAudioFile) throws -> ClosedRange<Double>? {
        let format = file.processingFormat
        let blockFrames = AVAudioFrameCount(format.sampleRate * blockSeconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: blockFrames) else { return nil }
        file.framePosition = 0
        var loudness: [Float] = []
        while file.framePosition < file.length {
            try file.read(into: buffer, frameCount: blockFrames)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            var sum: Float = 0
            for channel in 0..<Int(format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) { sum += channels[channel][frame] * channels[channel][frame] }
            }
            loudness.append((sum / Float(Int(buffer.frameLength) * Int(format.channelCount))).squareRoot())
        }
        return SilenceTrim.soundSpan(blockLoudness: loudness, blockSeconds: blockSeconds)
    }

    private static func trimmedCopy(of reader: AVAudioFile, at url: URL, keeping range: ClosedRange<Double>) throws -> URL {
        let format = reader.processingFormat
        let copyURL = url.deletingLastPathComponent().appendingPathComponent(".trimming-" + url.lastPathComponent)
        try? FileManager.default.removeItem(at: copyURL)
        let writer = try AVAudioFile(
            forWriting: copyURL, settings: aacSettings(for: format), commonFormat: .pcmFormatFloat32, interleaved: format.isInterleaved
        )
        let endFrame = min(reader.length, AVAudioFramePosition(range.upperBound * format.sampleRate))
        reader.framePosition = AVAudioFramePosition(range.lowerBound * format.sampleRate)
        let chunk: AVAudioFrameCount = 48_000
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: chunk) else { return copyURL }
        while reader.framePosition < endFrame {
            try reader.read(into: buffer, frameCount: AVAudioFrameCount(min(Int64(chunk), endFrame - reader.framePosition)))
            guard buffer.frameLength > 0 else { break }
            try writer.write(from: buffer)
        }
        return copyURL
    }
}
