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
    /// The start of the call, the same for both tracks: that keeps them in step.
    private let startedAt: Date
    /// Audio was missed before the next buffer. True at first: a device takes up to seconds to start.
    private var missesTime = true
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var writtenFrames: Int64 = 0
    private let onLevel: @Sendable (Float) -> Void
    private var lastLevelAt = Date.distantPast
    private var lastBufferAt = Date()
    private var handover = SourceHandover()

    /// How long ago the device in use delivered audio. A long time means it stopped, or never began. Audio of the
    /// previous device, which goes on during a switch, does not count.
    var secondsWithoutAudio: TimeInterval {
        lock.withLock { Date().timeIntervalSince(lastBufferAt) }
    }

    /// `onLevel` gets the loudness about ten times a second, from the audio thread.
    init(outputURL: URL, format: AVAudioFormat, startedAt: Date, logCategory: String, onLevel: @escaping @Sendable (Float) -> Void) throws {
        self.onLevel = onLevel
        self.startedAt = startedAt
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
    }

    static let fileSampleRate: Double = 48_000

    /// Call when the audio starts again after an interruption. The missed time becomes silence with the next audio.
    func resume() {
        lock.withLock {
            missesTime = true
            lastBufferAt = Date()
        }
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        reportLevel(of: buffer)
        lock.withLock { writeLocked(buffer) }
    }

    /// The next buffer from `source` takes over from the source that writes now.
    func expect(source: Int) {
        lock.withLock {
            handover.expect(source)
            // A new device gets its time to start before the silence counts as a failure.
            lastBufferAt = Date()
        }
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
                // No source may have delivered for a while, such as after unplugging a headset.
                missesTime = true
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
        if !handover.isWaiting { lastBufferAt = Date() }
        if missesTime {
            missesTime = false
            writeSilence(to: file, before: buffer)
        }
        if buffer.format == file.processingFormat {
            converter = nil
        } else if converter?.inputFormat != buffer.format {
            // Another device, or the format changed before the change was reported.
            converter = AVAudioConverter(from: buffer.format, to: file.processingFormat)
            // A stereo microphone in a mono file: mix both, the voice can be on either side.
            converter?.downmix = buffer.format.channelCount > file.processingFormat.channelCount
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
    private func writeSilence(to file: AVAudioFile, before buffer: AVAudioPCMBuffer) {
        let format = file.processingFormat
        var missing = AudioTimeline.missingFrames(
            // The buffer holds the sound up to now, so the silence ends where it begins.
            elapsedSeconds: Date().timeIntervalSince(startedAt) - Double(buffer.frameLength) / buffer.format.sampleRate,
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
