import AVFoundation
import Foundation
import os

/// Records the default microphone to an AAC file.
///
/// When the input device changes during a call (a headset or AirPods are connected), the audio
/// engine stops. The recorder then starts again on the new device and keeps writing to the same file.
final class MicrophoneRecorder: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")
    private var file: ContinuousAudioFile?
    private var configurationObserver: NSObjectProtocol?
    private let onUpdate: @Sendable (ChannelUpdate) -> Void

    init(onUpdate: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.onUpdate = onUpdate
    }

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(outputURL: URL) throws {
        let onUpdate = self.onUpdate
        file = try ContinuousAudioFile(
            outputURL: outputURL,
            format: engine.inputNode.outputFormat(forBus: 0),
            logCategory: "microphone",
            onLevel: { onUpdate(.level($0)) }
        )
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
        file?.close()
        file = nil
    }

    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let file = self.file
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            file?.write(buffer)
        }
        engine.prepare()
        try engine.start()
        onUpdate(.device(name: AudioDevices.defaultInputName() ?? String(localized: "Microfoon"), sampleRate: format.sampleRate))
    }

    private func restartOnNewDevice() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        file?.continueWith(format: engine.inputNode.outputFormat(forBus: 0))
        do {
            try startEngine()
        } catch {
            logger.error("Microphone could not continue on the new input device: \(error.localizedDescription, privacy: .public)")
        }
    }
}
