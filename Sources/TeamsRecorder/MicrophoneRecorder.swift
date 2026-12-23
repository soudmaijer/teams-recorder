import AVFoundation
import CoreAudio
import Foundation
import os
import TeamsRecorderCore

/// Records a microphone to an AAC file: the one chosen in the settings, else the one Teams uses.
///
/// Teams chooses its own microphone, separate from the macOS input setting, so the recorder looks for the device
/// Teams records from, and follows it when you switch. It only decides when another engine is needed:
/// `EngineSwitcher` replaces the engine, `MicrophoneEngine` talks to macOS, `ContinuousAudioFile` keeps one track.
final class MicrophoneRecorder: @unchecked Sendable {
    private let queue = DispatchQueue(label: "MicrophoneRecorder")
    private let file: ContinuousAudioFile
    private let onUpdate: @Sendable (ChannelUpdate) -> Void
    /// Set while the user is muted in Teams: the audio thread then writes silence.
    let muteFlag = MuteFlag()
    private lazy var watcher = DeviceWatcher(queue: queue)
    private lazy var switcher = EngineSwitcher<MicrophoneEngine>(
        wantsEchoCancellation: { MicrophonePreference().echoCancellation },
        makeEngine: { [unowned self] in makeEngine(echoCancellation: $0) }
    )
    private var recovery: ChannelRecovery?
    private var choiceObserver: NSObjectProtocol?
    private var switchCheck: DispatchSourceTimer?
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    /// The file is always mono, whatever the microphone delivers, so it does not depend on an engine that works.
    init(outputURL: URL, startedAt: Date, onUpdate: @escaping @Sendable (ChannelUpdate) -> Void) throws {
        self.onUpdate = onUpdate
        guard let mono = AVAudioFormat(standardFormatWithSampleRate: ContinuousAudioFile.fileSampleRate, channels: 1) else {
            throw CoreAudioError(status: -1, operation: "Microfoonbestand maken")
        }
        file = try ContinuousAudioFile(outputURL: outputURL, format: mono, startedAt: startedAt, logCategory: "microphone",
                                       onLevel: { onUpdate(.level($0)) })
    }

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    /// Never fails: a microphone that is not ready yet, such as a headset going to call mode, is tried again.
    func start() {
        let recovery = ChannelRecovery(
            queue: queue,
            logCategory: "microphone",
            channelName: String(localized: "De microfoon"),
            restart: { [weak self] in try self?.startEngine() },
            secondsWithoutAudio: { [file] in file.secondsWithoutAudio },
            onGiveUp: { [onUpdate] in onUpdate(.failed) }
        )
        self.recovery = recovery
        recovery.startNow()
        recovery.startWatching()
        watchDevices()
    }

    func stop() {
        recovery?.stopWatching()
        recovery = nil
        switchCheck?.cancel()
        switchCheck = nil
        if let choiceObserver { NotificationCenter.default.removeObserver(choiceObserver) }
        choiceObserver = nil
        let stopped = queue.sync { () -> [MicrophoneEngine] in
            watcher.stop()
            return switcher.stop()
        }
        file.close()
        // macOS can still deliver a queued notice to a stopped engine; releasing it at once crashed the app.
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { _ = stopped }
    }

    // MARK: - The engine. All of this runs on the queue.

    /// The one route to a running microphone, for the first start and every restart.
    private func startEngine() throws {
        try switcher.start(afterSilence: file.secondsWithoutAudio > ChannelRecovery.stallSeconds)
        guard let engine = switcher.current else { return }
        onUpdate(.device(name: engine.device?.device.name ?? String(localized: "Microfoon"), sampleRate: engine.sampleRate))
    }

    private func makeEngine(echoCancellation: Bool) -> MicrophoneEngine {
        file.expect(source: switcher.source + 1)
        return MicrophoneEngine(
            device: chosenDevice(), echoCancellation: echoCancellation,
            onBuffer: { [weak self, file, muteFlag] buffer, source in
                if muteFlag.isMuted { Self.silence(buffer) }
                if case .tookOver = file.write(buffer, from: source) {
                    self?.queue.async { self?.switcher.delivered(source: source) }
                }
            },
            onConfigurationChange: { [weak self] source in
                self?.queue.async { self?.configurationChanged(source: source) }
            }
        )
    }

    private func chosenDevice() -> MicrophoneEngine.Device? {
        let devices = AudioDevices.inputDevices()
        let uid = MicrophoneSelection.choose(
            devices: devices.map(\.device),
            preferredUID: MicrophonePreference().deviceUID,
            currentUID: switcher.current?.device?.device.uid,
            defaultUID: AudioDevices.defaultInputUID()
        )
        return devices.first { $0.device.uid == uid }
    }

    /// Restarts when the recording should use another device than it does.
    private func followChoice() {
        guard let engine = switcher.current, chosenDevice()?.device.uid != engine.device?.device.uid else { return }
        logger.notice("Another microphone is used now")
        recovery?.deviceChanged()
    }

    /// Setting up an engine makes macOS report a configuration change too. Restarting on each report made the
    /// microphone restart every 0.7 seconds, so it only counts when the engine stopped or the device is another one.
    private func configurationChanged(source: Int) {
        guard source == switcher.source, let engine = switcher.current else { return }
        guard engine.isRunning else {
            logger.notice("macOS stopped the microphone, restarting")
            recovery?.deviceChanged()
            return
        }
        followChoice()
    }

    private func watchDevices() {
        choiceObserver = NotificationCenter.default.addObserver(forName: .microphoneChoiceChanged, object: nil, queue: nil) { [weak self] _ in
            self?.recovery?.deviceChanged()
        }
        let changed = { [weak self] in self?.followChoice() ?? () }
        queue.sync {
            watcher.watch(DeviceWatcher.system, kAudioHardwarePropertyDevices, changed)
            watcher.watch(DeviceWatcher.system, kAudioHardwarePropertyDefaultInputDevice, changed)
            watcher.watch(DeviceWatcher.system, kAudioHardwarePropertyProcessObjectList, changed)
            for input in AudioDevices.inputDevices() {
                watcher.watch(input.id, kAudioDevicePropertyDeviceIsRunningSomewhere, changed)
            }
        }
        // macOS does not announce every switch of the microphone inside Teams, so also check each second.
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler(handler: changed)
        timer.resume()
        switchCheck = timer
    }

    /// Zeroes the samples in place. The frame count stays, so the track keeps its timeline.
    private static func silence(_ buffer: AVAudioPCMBuffer) {
        for audioBuffer in UnsafeMutableAudioBufferListPointer(buffer.mutableAudioBufferList) {
            MuteSilencer.apply(muted: true, to: UnsafeMutableBufferPointer<Float>(audioBuffer))
        }
    }
}
