import AVFoundation
import Foundation
import os

/// Records the default microphone to an AAC file.
///
/// When the input device changes during a call (a headset or AirPods are connected), the audio
/// engine stops and often delivers nothing after a plain restart. The recorder then builds a new
/// engine on the new device and keeps writing to the same file.
final class MicrophoneRecorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "MicrophoneRecorder")
    private var engine = AVAudioEngine()
    private var file: ContinuousAudioFile?
    private var configurationObserver: NSObjectProtocol?
    private var recovery: ChannelRecovery?
    private let onUpdate: @Sendable (ChannelUpdate) -> Void
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    init(onUpdate: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.onUpdate = onUpdate
    }

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(outputURL: URL) throws {
        let onUpdate = self.onUpdate
        let file = try ContinuousAudioFile(
            outputURL: outputURL,
            format: engine.inputNode.outputFormat(forBus: 0),
            logCategory: "microphone",
            onLevel: { onUpdate(.level($0)) }
        )
        self.file = file
        let recovery = ChannelRecovery(
            queue: queue,
            logCategory: "microphone",
            channelName: String(localized: "De microfoon"),
            restart: { [weak self] in try self?.restartOnNewDevice() },
            secondsWithoutAudio: { file.secondsWithoutAudio }
        )
        self.recovery = recovery
        do {
            try queue.sync { try startEngine() }
        } catch {
            // A Bluetooth headset is often not ready yet while Teams switches it to call mode.
            logger.error("Microphone did not start, trying again: \(error.localizedDescription, privacy: .public)")
            queue.sync { stopEngine() }
            recovery.deviceChanged()
        }
        recovery.startWatching()
    }

    func stop() {
        recovery?.stopWatching()
        recovery = nil
        queue.sync { stopEngine() }
        file?.close()
        file = nil
    }

    /// Runs on the queue.
    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let file = self.file
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            file?.write(buffer)
        }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            self?.recovery?.deviceChanged()
        }
        engine.prepare()
        try engine.start()
        onUpdate(.device(name: AudioDevices.defaultInputName() ?? String(localized: "Microfoon"), sampleRate: format.sampleRate))
    }

    /// Runs on the queue.
    private func stopEngine() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// Runs on the queue, through `ChannelRecovery`.
    private func restartOnNewDevice() throws {
        guard let file else { return }
        stopEngine()
        engine = AVAudioEngine()
        file.continueWith(format: engine.inputNode.outputFormat(forBus: 0))
        do {
            try startEngine()
        } catch {
            stopEngine()
            throw error
        }
    }
}
