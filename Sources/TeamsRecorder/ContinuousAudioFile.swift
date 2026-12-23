import AVFoundation
import Foundation
import os
import TeamsRecorderCore

/// An audio file that keeps one format while the audio device under it changes.
///
/// Buffers in another format (a Bluetooth headset records at 16 kHz, for example) are converted
/// to the format of the first device. Without that, the file plays too fast or too slow.
/// Safe to use from the audio thread and from device change notifications.
final class ContinuousAudioFile: @unchecked Sendable {
    private let lock = NSLock()
    private let logger: Logger
    private let startedAt = Date()
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var writtenFrames: Int64 = 0
    private let onLevel: @Sendable (Float) -> Void
    private var lastLevelAt = Date.distantPast
    private var lastBufferAt = Date()
    private var handover = SourceHandover()

    /// How long ago the last audio arrived. A long time means the device stopped delivering.
    var secondsWithoutAudio: TimeInterval {
        lock.withLock { Date().timeIntervalSince(lastBufferAt) }
    }

    /// `onLevel` gets the loudness about ten times a second, from the audio thread.
    init(outputURL: URL, format: AVAudioFormat, logCategory: String, onLevel: @escaping @Sendable (Float) -> Void) throws {
        self.onLevel = onLevel
        logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: logCategory)
        // Always 48 kHz: AAC cannot store 16 kHz at this bit rate, and a Bluetooth headset in call
        // mode delivers 16 kHz. Audio in any other rate is converted.
        guard let fileFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: Self.fileSampleRate,
            channels: FirstChannel.storedChannels(for: format.channelCount),
            interleaved: format.isInterleaved
        ) else {
            throw CoreAudioError(status: -1, operation: String(localized: "Lezen van tap-formaat"))
        }
        let audioFile = try AVAudioFile(
            forWriting: outputURL,
            settings: aacSettings(for: fileFormat),
            commonFormat: .pcmFormatFloat32,
            interleaved: format.isInterleaved
        )
        file = audioFile
        if format != audioFile.processingFormat {
            converter = AVAudioConverter(from: format, to: audioFile.processingFormat)
        }
    }

    static let fileSampleRate: Double = 48_000

    /// Call when the device under the file changes. Fills the missed time with silence.
    func continueWith(format: AVAudioFormat) {
        lock.withLock {
            guard let file else { return }
            converter = format == file.processingFormat ? nil : AVAudioConverter(from: format, to: file.processingFormat)
            writeSilence(to: file)
            lastBufferAt = Date()
        }
        logger.notice("Continues in format \(format.description, privacy: .public)")
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        reportLevel(of: buffer)
        lock.withLock { writeLocked(buffer) }
    }

    /// The next buffer from `source` takes over from the source that writes now.
    func expect(source: Int) {
        lock.withLock { handover.expect(source) }
    }

    /// Writes a buffer from one of several sources, such as the old and the new microphone during a
    /// switch. When this buffer took over, the decision names the replaced source, so it can be stopped.
    @discardableResult
    func write(_ buffer: AVAudioPCMBuffer, from source: Int) -> SourceHandover.Decision {
        let decision = lock.withLock { () -> SourceHandover.Decision in
            let decision = handover.decide(for: source)
            switch decision {
            case .drop: break
            case .write: writeLocked(buffer)
            case .tookOver:
                // Fills the time when no source delivered, such as an unplugged headset.
                if let file { writeSilence(to: file) }
                writeLocked(buffer)
            }
            return decision
        }
        if decision != .drop { reportLevel(of: buffer) }
        if case .tookOver = decision {
            logger.notice("Source \(source) took over in format \(buffer.format.description, privacy: .public)")
        }
        return decision
    }

    /// Called with the lock held.
    private func writeLocked(_ original: AVAudioPCMBuffer) {
        guard let file, let buffer = FirstChannel.reduce(original) else { return }
        lastBufferAt = Date()
        if buffer.format == file.processingFormat {
            converter = nil
        } else if converter?.inputFormat != buffer.format {
            // Another device, or the format changed before the change was reported.
            converter = AVAudioConverter(from: buffer.format, to: file.processingFormat)
        }
        guard let output = converted(buffer, to: file.processingFormat) else { return }
        do {
            try file.write(from: output)
            writtenFrames += Int64(output.frameLength)
        } catch {
            logger.error("Writing audio failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func reportLevel(of buffer: AVAudioPCMBuffer) {
        guard let samples = buffer.floatChannelData?[0] else { return }
        let isDue = lock.withLock {
            guard Date().timeIntervalSince(lastLevelAt) >= 0.1 else { return false }
            lastLevelAt = Date()
            return true
        }
        guard isDue else { return }
        onLevel(AudioLevel.meter(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength))))
    }

    /// Finalizes the file.
    func close() {
        lock.withLock { file = nil }
    }

    /// Called with the lock held.
    private func converted(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let converter, converter.inputFormat == buffer.format else { return buffer.format == format ? buffer : nil }
        let ratio = format.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 1
        guard let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: capacity) else { return nil }
        nonisolated(unsafe) var delivered = false
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            if delivered {
                status.pointee = .noDataNow
                return nil
            }
            delivered = true
            status.pointee = .haveData
            return buffer
        }
        if let error {
            logger.error("Converting audio failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return output
    }

    /// Called with the lock held.
    private func writeSilence(to file: AVAudioFile) {
        let format = file.processingFormat
        var missing = AudioTimeline.missingFrames(
            elapsedSeconds: Date().timeIntervalSince(startedAt),
            writtenFrames: writtenFrames,
            sampleRate: format.sampleRate
        )
        while missing > 0 {
            let count = AVAudioFrameCount(min(missing, 48_000))
            guard let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return }
            silence.frameLength = count  // a new buffer is filled with zeros
            guard (try? file.write(from: silence)) != nil else { return }
            writtenFrames += Int64(count)
            missing -= Int64(count)
        }
    }
}
