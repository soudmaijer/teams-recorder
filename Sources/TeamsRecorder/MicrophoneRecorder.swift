import ObjCExceptions
import AudioToolbox
import AVFoundation
import Foundation
import os
import TeamsRecorderCore

/// Records a microphone to an AAC file: the one chosen in the settings, else the one Teams uses.
///
/// Teams chooses its own microphone, separate from the macOS input setting, so the recorder looks
/// for the input device Teams records from. When that changes (you switch to a headset, or choose
/// another microphone), it starts a new audio engine on that device while the old one keeps
/// recording. The new engine takes over with its first audio, so the switch leaves no gap.
final class MicrophoneRecorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "MicrophoneRecorder")
    private var engine = AVAudioEngine()
    /// Identifies the engine's audio in the file, so the old and the new engine can both deliver during a switch.
    private var engineSource = 1
    /// Engines that keep recording until the new engine delivers audio.
    private var outgoingEngines: [AVAudioEngine] = []
    /// Engines replaced after a device change. macOS can still deliver a queued notice to an old
    /// engine; releasing it at once crashed the app. They are released a while after the recording.
    private var retiredEngines: [AVAudioEngine] = []
    private var file: ContinuousAudioFile?
    private var currentUID: String?
    /// Whether the current engine runs Apple's voice processing, which takes the speaker sound out of the microphone.
    private var voiceProcessing = false
    private var configurationObserver: NSObjectProtocol?
    private var choiceObserver: NSObjectProtocol?
    private var switchCheck: DispatchSourceTimer?
    private var deviceListeners: [(AudioObjectID, AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    private var recovery: ChannelRecovery?
    private let onUpdate: @Sendable (ChannelUpdate) -> Void
    /// Set while the user is muted in Teams: the audio thread then writes silence.
    let muteFlag = MuteFlag()
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    init(onUpdate: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.onUpdate = onUpdate
    }

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(outputURL: URL) throws {
        let onUpdate = self.onUpdate
        let format = queue.sync { () -> AVAudioFormat in
            prepareEngine(echoCancellation: MicrophonePreference().echoCancellation)
            let format = tapFormat()
            guard voiceProcessing, !Self.isUsable(format) else { return format }
            // With voice processing on, macOS can report a format without channels, and no file can be made for it.
            logger.notice("Echo cancellation off: the microphone reported \(format.sampleRate) Hz, \(format.channelCount) channels with it")
            retiredEngines.append(engine)
            engine = AVAudioEngine()
            engineSource += 1
            prepareEngine(echoCancellation: false)
            return tapFormat()
        }
        let file: ContinuousAudioFile
        do {
            file = try ContinuousAudioFile(outputURL: outputURL, format: format, logCategory: "microphone", onLevel: { onUpdate(.level($0)) })
        } catch {
            // The prepared engine can still get a notice from macOS: releasing it with this recorder crashed the app.
            releaseEnginesLater()
            throw error
        }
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
            try queue.sync { try startEngineFallingBack() }
        } catch {
            // A Bluetooth headset is often not ready yet while Teams switches it to call mode.
            logger.error("Microphone did not start, trying again: \(error.localizedDescription, privacy: .public)")
            queue.sync { stopEngine() }
            recovery.deviceChanged()
        }
        recovery.startWatching()
        watchDevices()
    }

    func stop() {
        recovery?.stopWatching()
        recovery = nil
        unwatchDevices()
        queue.sync {
            stopEngine()
            stopOutgoingEngines()
        }
        file?.close()
        file = nil
        releaseEnginesLater()
    }

    /// Keeps the engines alive for a while: macOS can still deliver a queued notice to a stopped engine,
    /// and releasing it at once crashes the app. A new, empty engine takes the current one's place.
    private func releaseEnginesLater() {
        let retired = queue.sync { () -> [AVAudioEngine] in
            let engines = retiredEngines + [engine]
            retiredEngines = []
            engine = AVAudioEngine()
            return engines
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { _ = retired }
    }

    // MARK: - Choosing the device

    /// Turns on echo cancellation when asked, then points the engine at the chosen device.
    /// When the device cannot be chosen with voice processing on, it records that device without it.
    /// Runs on the queue, before the engine starts.
    private func prepareEngine(echoCancellation: Bool) {
        voiceProcessing = echoCancellation && enableVoiceProcessing()
        if !selectDevice() && voiceProcessing {
            disableVoiceProcessing()
            logger.notice("Echo cancellation off: the microphone could not be chosen with it")
            selectDevice()
        }
    }

    private static func isUsable(_ format: AVAudioFormat) -> Bool {
        format.sampleRate > 0 && format.channelCount > 0
    }

    /// Voice processing changes the format the input node delivers (often mono, at another rate).
    private func tapFormat() -> AVAudioFormat {
        voiceProcessing ? engine.inputNode.outputFormat(forBus: 0) : engine.inputNode.inputFormat(forBus: 0)
    }

    /// Runs on the queue, while the engine is stopped. Returns whether voice processing is on.
    private func enableVoiceProcessing() -> Bool {
        let input = engine.inputNode
        do {
            try input.setVoiceProcessingEnabled(true)
        } catch {
            logger.notice("Echo cancellation off: voice processing could not be enabled")
            return false
        }
        // Voice processing turns other audio down by default, which would make the call itself quieter.
        input.voiceProcessingOtherAudioDuckingConfiguration = AVAudioVoiceProcessingOtherAudioDuckingConfiguration(
            enableAdvancedDucking: false,
            duckingLevel: .min
        )
        logger.notice("Echo cancellation on")
        return true
    }

    /// Runs on the queue, while the engine is stopped.
    private func disableVoiceProcessing() {
        try? engine.inputNode.setVoiceProcessingEnabled(false)
        voiceProcessing = false
    }

    /// Points the engine at the chosen device. Runs on the queue, before the engine starts.
    /// Returns false when the device could not be chosen.
    @discardableResult
    private func selectDevice() -> Bool {
        let devices = AudioDevices.inputDevices()
        let uid = MicrophoneSelection.choose(
            devices: devices.map(\.device),
            preferredUID: MicrophonePreference().deviceUID,
            currentUID: currentUID,
            defaultUID: AudioDevices.defaultInputUID()
        )
        guard let uid, let entry = devices.first(where: { $0.device.uid == uid }), let unit = engine.inputNode.audioUnit else { return true }
        var deviceID = entry.id
        let status = AudioUnitSetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &deviceID, UInt32(MemoryLayout<AudioObjectID>.size))
        if status == noErr {
            currentUID = uid
            logger.notice("Recording microphone \(entry.device.name, privacy: .public)")
            return true
        }
        logger.error("Could not choose microphone \(entry.device.name, privacy: .public) (OSStatus \(status))")
        return false
    }

    /// Whether the device the recording should use differs from the one it uses. Runs on the queue.
    private func choiceDiffers() -> Bool {
        let choice = MicrophoneSelection.choose(
            devices: AudioDevices.inputDevices().map(\.device),
            preferredUID: MicrophonePreference().deviceUID,
            currentUID: currentUID,
            defaultUID: AudioDevices.defaultInputUID()
        )
        return choice != currentUID
    }

    /// Restarts on the right device when Teams starts using another microphone, or you choose one.
    private func watchDevices() {
        choiceObserver = NotificationCenter.default.addObserver(forName: .microphoneChoiceChanged, object: nil, queue: nil) { [weak self] _ in
            self?.recovery?.deviceChanged()
        }
        let system = AudioObjectID(kAudioObjectSystemObject)
        var targets: [(AudioObjectID, AudioObjectPropertySelector)] = [
            (system, kAudioHardwarePropertyDevices),
            (system, kAudioHardwarePropertyDefaultInputDevice),
        ]
        targets += AudioDevices.inputDevices().map { ($0.id, kAudioDevicePropertyDeviceIsRunningSomewhere) }
        targets.append((system, kAudioHardwarePropertyProcessObjectList))
        for (objectID, selector) in targets {
            var address = globalAddress(selector)
            let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
                guard let self, self.choiceDiffers() else { return }
                self.logger.notice("Teams uses another microphone")
                self.recovery?.deviceChanged()
            }
            if AudioObjectAddPropertyListenerBlock(objectID, &address, queue, block) == noErr {
                deviceListeners.append((objectID, address, block))
            }
        }
        // macOS does not announce every switch of the microphone inside Teams, so also check each second.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in
            guard let self, self.engine.isRunning, self.choiceDiffers() else { return }
            self.logger.notice("Teams uses another microphone")
            self.recovery?.deviceChanged()
        }
        timer.resume()
        switchCheck = timer
    }

    private func unwatchDevices() {
        switchCheck?.cancel()
        switchCheck = nil
        if let choiceObserver {
            NotificationCenter.default.removeObserver(choiceObserver)
        }
        choiceObserver = nil
        for (objectID, address, block) in deviceListeners {
            var address = address
            AudioObjectRemovePropertyListenerBlock(objectID, &address, queue, block)
        }
        deviceListeners = []
    }

    // MARK: - The engine

    /// Runs on the queue.
    private func startEngine() throws {
        let input = engine.inputNode
        // Tap in the hardware's format. Right after a switch the engine can still report the rate of the
        // previous device (16 kHz from a headset while the MacBook microphone runs at 48 kHz), and a tap
        // in that format fails. A device that just disappeared reports 0 Hz or 0 channels: throwing lets
        // the recovery retry once the device has settled.
        let format = tapFormat()
        guard Self.isUsable(format) else {
            throw CoreAudioError(status: kAudioHardwareBadDeviceError, operation: "Microfoon starten")
        }
        let file = self.file
        let source = engineSource
        let muteFlag = self.muteFlag
        file?.expect(source: source)
        // installTap raises an Objective-C exception for any check it does not like. Catch it here,
        // so a failed start is a retry instead of a crash.
        var tapError: NSError?
        let installed = ObjCTry({
            input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
                if muteFlag.isMuted { Self.silence(buffer) }
                if case .tookOver = file?.write(buffer, from: source) {
                    self?.queue.async { self?.stopOutgoingEngines() }
                }
            }
        }, &tapError)
        if !installed { throw tapError ?? CoreAudioError(status: kAudioHardwareUnspecifiedError, operation: "Microfoon starten") }
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
        ) { [weak self] _ in
            self?.configurationChanged()
        }
        engine.prepare()
        try engine.start()
        let name = AudioDevices.inputDevices().first { $0.device.uid == currentUID }?.device.name
        onUpdate(.device(name: name ?? String(localized: "Microfoon"), sampleRate: format.sampleRate))
    }

    /// Starts the engine; when it does not start with voice processing, starts a new engine without it,
    /// so echo cancellation never costs the recording. Runs on the queue.
    private func startEngineFallingBack() throws {
        do {
            try startEngine()
        } catch where voiceProcessing {
            logger.notice("Echo cancellation off: the microphone did not start with it")
            stopEngine()
            retiredEngines.append(engine)
            engine = AVAudioEngine()
            engineSource += 1
            prepareEngine(echoCancellation: false)
            if outgoingEngines.isEmpty { file?.continueWith(format: tapFormat()) }
            try startEngine()
        }
    }

    /// Choosing the device on a new engine makes macOS report a configuration change. Restarting on
    /// that report made the microphone restart every 0.7 seconds, which made the call audio stutter.
    /// So a report only restarts when the engine stopped or another device should be recorded.
    private func configurationChanged() {
        queue.async { [self] in
            guard !engine.isRunning || choiceDiffers() else { return }
            logger.notice("Microphone configuration changed, restarting")
            recovery?.deviceChanged()
        }
    }

    /// Zeroes the samples in place. The frame count stays, so the track keeps its timeline.
    private static func silence(_ buffer: AVAudioPCMBuffer) {
        let frames = Int(buffer.frameLength)
        if let channels = buffer.floatChannelData {
            let count = buffer.format.isInterleaved ? 1 : Int(buffer.format.channelCount)
            let samplesPerChannel = buffer.format.isInterleaved ? frames * Int(buffer.format.channelCount) : frames
            for channel in 0..<count {
                MuteSilencer.apply(muted: true, to: UnsafeMutableBufferPointer(start: channels[channel], count: samplesPerChannel))
            }
        } else {
            for audioBuffer in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
                if let data = audioBuffer.mData { memset(data, 0, Int(audioBuffer.mDataByteSize)) }
            }
        }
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

    /// Runs on the queue.
    private func stopOutgoingEngines() {
        guard !outgoingEngines.isEmpty else { return }
        for outgoing in outgoingEngines {
            outgoing.inputNode.removeTap(onBus: 0)
            outgoing.stop()
        }
        logger.notice("Stopped \(self.outgoingEngines.count) previous microphone engine(s)")
        retiredEngines += outgoingEngines
        outgoingEngines = []
    }

    /// Runs on the queue, through `ChannelRecovery`.
    private func restartOnNewDevice() throws {
        guard let file else { return }
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        if engine.isRunning {
            // Keeps recording until the new engine delivers, which takes a Bluetooth headset a few seconds.
            outgoingEngines.append(engine)
        } else {
            stopEngine()
            retiredEngines.append(engine)
        }
        engine = AVAudioEngine()
        engineSource += 1
        prepareEngine(echoCancellation: MicrophonePreference().echoCancellation)
        if outgoingEngines.isEmpty {
            file.continueWith(format: tapFormat())
        }
        do {
            try startEngineFallingBack()
        } catch {
            stopEngine()
            throw error
        }
    }
}
