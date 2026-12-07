import AVFoundation
import Foundation
import os
import TeamsRecorderCore

/// Records the default microphone to an AAC file.
///
/// When the input device changes during a call (a headset or AirPods are connected), the audio
/// engine stops. The recorder then starts again on the new device and keeps writing to the same
/// file, converted to the format of the first device.
final class MicrophoneRecorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")
    private var file: AVAudioFile?
    private var converter: AVAudioConverter?
    private var writtenFrames: Int64 = 0
    private var startedAt = Date()
    private var configurationObserver: NSObjectProtocol?

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(outputURL: URL) throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        file = try AVAudioFile(
            forWriting: outputURL,
            settings: aacSettings(for: format),
            commonFormat: .pcmFormatFloat32,
            interleaved: format.isInterleaved
        )
        startedAt = Date()
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            self?.restartOnNewDevice()
        }
        try startEngine()
    }

    func stop() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        lock.withLock { file = nil }
    }

    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        lock.withLock {
            guard let file else { return }
            converter = format == file.processingFormat
                ? nil
                : AVAudioConverter(from: format, to: file.processingFormat)
        }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.write(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    private func restartOnNewDevice() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        fillMissedTimeWithSilence()
        do {
            try startEngine()
            logger.notice("Microphone continues on a new input device")
        } catch {
            logger.error("Microphone could not continue on the new input device: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func write(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard let file else { return }
            guard let output = converted(buffer, to: file.processingFormat) else { return }
            do {
                try file.write(from: output)
                writtenFrames += Int64(output.frameLength)
            } catch {
                logger.error("Writing the microphone failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    /// Called with the lock held.
    private func converted(_ buffer: AVAudioPCMBuffer, to format: AVAudioFormat) -> AVAudioPCMBuffer? {
        guard let converter else { return buffer }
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
            logger.error("Converting the microphone failed: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        return output
    }

    private func fillMissedTimeWithSilence() {
        lock.withLock {
            guard let file else { return }
            let format = file.processingFormat
            var missing = MicrophoneTimeline.missingFrames(
                elapsedSeconds: Date().timeIntervalSince(startedAt),
                writtenFrames: writtenFrames,
                sampleRate: format.sampleRate
            )
            while missing > 0 {
                let count = AVAudioFrameCount(min(missing, 48_000))
                guard let silence = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: count) else { return }
                silence.frameLength = count  // a new buffer is filled with zeros
                do {
                    try file.write(from: silence)
                } catch {
                    return
                }
                writtenFrames += Int64(count)
                missing -= Int64(count)
            }
        }
    }
}
