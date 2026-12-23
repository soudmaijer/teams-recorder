import AudioToolbox
import AVFoundation
import ObjCExceptions
import os
import TeamsRecorderCore

/// One `AVAudioEngine` on one microphone, with or without echo cancellation. What macOS needs to make that work
/// belongs here; when to start another one is up to `EngineSwitcher`.
final class MicrophoneEngine: RecordingEngine, @unchecked Sendable {
    typealias Device = (id: AudioObjectID, device: InputDevice)

    /// The device to record; nil records the macOS input device.
    let device: Device?
    private let echoCancellation: Bool
    private let engine = AVAudioEngine()
    private let onBuffer: @Sendable (AVAudioPCMBuffer, Int) -> Void
    /// macOS changed something about the audio of this engine, with its source number. Any thread.
    private let onConfigurationChange: @Sendable (Int) -> Void
    private var configurationObserver: NSObjectProtocol?
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    init(device: Device?, echoCancellation: Bool, onBuffer: @escaping @Sendable (AVAudioPCMBuffer, Int) -> Void,
         onConfigurationChange: @escaping @Sendable (Int) -> Void) {
        self.device = device
        self.echoCancellation = echoCancellation
        self.onBuffer = onBuffer
        self.onConfigurationChange = onConfigurationChange
    }

    var isRunning: Bool { engine.isRunning }

    private(set) var sampleRate: Double = 0

    func start(source: Int) throws {
        do {
            if echoCancellation { try enableVoiceProcessing() }
            try selectDevice()
            try installTap(source: source)
            configurationObserver = NotificationCenter.default.addObserver(
                forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
            ) { [onConfigurationChange] _ in onConfigurationChange(source) }
            engine.prepare()
            try engine.start()
        } catch {
            logger.notice("Microphone did not start, echo cancellation \(self.echoCancellation ? "on" : "off", privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw error
        }
        logger.notice("Recording \(self.device?.device.name ?? "the default microphone", privacy: .public), echo cancellation \(self.echoCancellation ? "on" : "off", privacy: .public)")
    }

    func stop() {
        if let configurationObserver { NotificationCenter.default.removeObserver(configurationObserver) }
        configurationObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    /// Apple's voice processing takes the speaker sound out of the microphone.
    private func enableVoiceProcessing() throws {
        try engine.inputNode.setVoiceProcessingEnabled(true)
        // Voice processing turns other audio down by default, which would make the call itself quieter.
        engine.inputNode.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
            enableAdvancedDucking: false,
            duckingLevel: .min
        )
    }

    private func selectDevice() throws {
        guard let device, let unit = engine.inputNode.audioUnit else { return }
        // The voice processing unit has two devices: element 0 is the speaker it listens along with, element 1 the
        // microphone. Setting element 0 made the microphone its speaker, and macOS stopped the unit again and again.
        let element: AudioUnitElement = echoCancellation ? 1 : 0
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var current = AudioObjectID(kAudioObjectUnknown)
        let read = AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, element, &current, &size)
        // Setting the same device again would still make voice processing set up its devices anew, which takes a second.
        if read == noErr && current == device.id { return }
        var deviceID = device.id
        let status = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, element, &deviceID, size)
        guard status != noErr else { return }
        logger.error("Could not choose microphone \(device.device.name, privacy: .public) (OSStatus \(status))")
        // Without echo cancellation there is nothing left to fall back to: the default microphone is better than none.
        if echoCancellation { throw CoreAudioError(status: status, operation: "Microfoon kiezen") }
    }

    private func installTap(source: Int) throws {
        let input = engine.inputNode
        // Without voice processing, tap in the hardware's format. Right after a switch the engine can still report
        // the rate of the previous device, and a tap in that format fails. Voice processing delivers a format of its own.
        let format = echoCancellation ? input.outputFormat(forBus: 0) : input.inputFormat(forBus: 0)
        // A device that just disappeared reports 0 Hz or 0 channels.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CoreAudioError(status: kAudioHardwareBadDeviceError, operation: "Microfoon starten")
        }
        sampleRate = format.sampleRate
        // installTap raises an Objective-C exception for any check it does not like: make it an error, not a crash.
        var tapError: NSError?
        let installed = ObjCTry({ [onBuffer] in
            input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in onBuffer(buffer, source) }
        }, &tapError)
        if !installed { throw tapError ?? CoreAudioError(status: kAudioHardwareUnspecifiedError, operation: "Microfoon starten") }
    }
}
