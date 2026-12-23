import AVFoundation
import CoreAudio
import Foundation
import os
import TeamsRecorderCore

/// Records the audio output of the given processes with a Core Audio process tap (macOS 14.2+).
/// Only the tapped processes are recorded, other system audio is not.
///
/// When the output device or its format changes during a call (a Bluetooth headset switches to
/// 16 kHz call mode, for example), the tap is created again on the new device. The file keeps the
/// format of the start, so it does not play too fast.
final class TeamsAudioTapRecorder: @unchecked Sendable {
    private let ioQueue = DispatchQueue(label: "TeamsAudioTapRecorder.io")
    private let controlQueue = DispatchQueue(label: "TeamsAudioTapRecorder.control")
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "tap")
    private var processObjectIDs: [AudioObjectID] = []
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var file: ContinuousAudioFile?
    private lazy var watcher = DeviceWatcher(queue: controlQueue)
    private let onUpdate: @Sendable (ChannelUpdate) -> Void
    private var outputDeviceName = ""
    private var recovery: ChannelRecovery?

    init(onUpdate: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.onUpdate = onUpdate
    }

    func start(processObjectIDs: [AudioObjectID], outputURL: URL, startedAt: Date) throws {
        try controlQueue.sync {
            self.processObjectIDs = processObjectIDs
            let format = try startTap(newFile: (outputURL, startedAt))
            logger.notice("Recording Teams audio in format \(format.description, privacy: .public)")
        }
        let recovery = ChannelRecovery(
            queue: controlQueue,
            logCategory: "tap",
            channelName: String(localized: "De Teams-audio"),
            restart: { [weak self] in try self?.restartOnNewDevice() },
            secondsWithoutAudio: { [weak self] in self?.file?.secondsWithoutAudio ?? 0 },
            onGiveUp: { [onUpdate] in onUpdate(.failed) }
        )
        self.recovery = recovery
        recovery.startWatching()
        controlQueue.sync {
            restartOnChange(of: DeviceWatcher.system, kAudioHardwarePropertyDefaultOutputDevice)
            restartOnChange(of: DeviceWatcher.system, kAudioHardwarePropertyDefaultSystemOutputDevice)
            watcher.watch(DeviceWatcher.system, kAudioHardwarePropertyProcessObjectList) { [weak self] in self?.checkProcesses() }
            // A process can have started between the tap and this listener.
            checkProcesses()
        }
    }

    /// Teams can start the process that plays the call after the recording started. A tap keeps the
    /// processes it was made with, so without a new tap that sound is recorded as silence.
    private func checkProcesses() {
        guard file != nil, hasNewProcesses() else { return }
        logger.notice("Teams started another audio process")
        recovery?.deviceChanged()
    }

    /// Runs on the control queue.
    private func hasNewProcesses() -> Bool {
        guard let current = try? TeamsAudioProcesses.current() else { return false }
        return !Set(current.map(\.objectID)).isSubset(of: processObjectIDs)
    }

    func stop() {
        recovery?.stopWatching()
        recovery = nil
        controlQueue.sync {
            watcher.stop()
            stopTap()
            file?.close()
            file = nil
        }
    }

    /// Creates the tap and its device. On the first call, also creates the file. Runs on the control queue.
    @discardableResult
    private func startTap(newFile: (url: URL, startedAt: Date)? = nil) throws -> AVAudioFormat {
        let tapDescription = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        tapDescription.uuid = UUID()
        tapDescription.muteBehavior = .unmuted
        tapDescription.isPrivate = true
        try checkStatus(AudioHardwareCreateProcessTap(tapDescription, &tapID), String(localized: "Aanmaken van process tap"))

        var streamDescription: AudioStreamBasicDescription = try readValue(
            tapID, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription()
        )
        try createAggregateDevice(tapUUID: tapDescription.uuid)

        // The tap reports 48 kHz, but the audio arrives at the rate of the output device. A Bluetooth
        // headset in call mode runs at 16 or 24 kHz; with the tap's rate the file plays 2 to 3 times too fast.
        let deviceRate: Float64 = (try? readValue(aggregateDeviceID, kAudioDevicePropertyNominalSampleRate, initial: Float64(0))) ?? 0
        if deviceRate > 0 && deviceRate != streamDescription.mSampleRate {
            logger.notice("Tap reports \(streamDescription.mSampleRate) Hz, the device runs at \(deviceRate) Hz")
            streamDescription.mSampleRate = deviceRate
        }
        guard let format = AVAudioFormat(streamDescription: &streamDescription) else {
            throw CoreAudioError(status: -1, operation: String(localized: "Lezen van tap-formaat"))
        }

        if let newFile {
            let onUpdate = self.onUpdate
            file = try ContinuousAudioFile(outputURL: newFile.url, format: format, startedAt: newFile.startedAt, logCategory: "tap", onLevel: { onUpdate(.level($0)) })
        } else {
            file?.resume()
        }
        let file = self.file
        let logger = self.logger
        // The IO proc runs on the serial IO queue only, so this state needs no lock.
        nonisolated(unsafe) var rateCheck = SampleRateCheck(declaredRate: format.sampleRate)
        nonisolated(unsafe) var bufferFormat = format
        try checkStatus(
            AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateDeviceID, ioQueue) { _, inputData, _, _, _ in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: bufferFormat, bufferListNoCopy: inputData, deallocator: nil) else {
                    return
                }
                if let realRate = rateCheck.record(frames: Int(buffer.frameLength), at: ProcessInfo.processInfo.systemUptime),
                   let corrected = AVAudioFormat(commonFormat: format.commonFormat, sampleRate: realRate, channels: format.channelCount, interleaved: format.isInterleaved),
                   let relabelled = AVAudioPCMBuffer(pcmFormat: corrected, bufferListNoCopy: inputData, deallocator: nil) {
                    logger.notice("Teams audio arrives at \(realRate) Hz, not \(bufferFormat.sampleRate) Hz: converting")
                    bufferFormat = corrected
                    file?.write(relabelled)
                    return
                }
                file?.write(buffer)
            },
            String(localized: "Aanmaken van IO-proc")
        )
        try checkStatus(AudioDeviceStart(aggregateDeviceID, ioProcID), String(localized: "Starten van tap-opname"))
        restartOnChange(of: tapID, kAudioTapPropertyFormat)
        // A headset changes its rate when it switches between call mode and music mode.
        restartOnChange(of: aggregateDeviceID, kAudioDevicePropertyNominalSampleRate)
        onUpdate(.device(name: outputDeviceName, sampleRate: format.sampleRate))
        return format
    }

    /// Runs on the control queue.
    private func stopTap() {
        watcher.forget(tapID)
        watcher.forget(aggregateDeviceID)
        if aggregateDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateDeviceID, ioProcID)
            if let ioProcID { AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID) }
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
        }
        // Wait for the last buffer write.
        ioQueue.sync {}
        ioProcID = nil
        aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    /// Runs on the control queue, through `ChannelRecovery`.
    private func restartOnNewDevice() throws {
        guard file != nil else { return }
        if let current = try? TeamsAudioProcesses.current().map(\.objectID), !current.isEmpty { processObjectIDs = current }
        stopTap()
        do {
            try startTap()
        } catch {
            // Leave nothing half made behind for the next attempt.
            stopTap()
            throw error
        }
    }

    /// Runs on the control queue.
    private func restartOnChange(of objectID: AudioObjectID, _ selector: AudioObjectPropertySelector) {
        watcher.watch(objectID, selector) { [weak self] in
            self?.logger.notice("Audio device changed (property \(Int(selector)))")
            self?.recovery?.deviceChanged()
        }
    }

    private func createAggregateDevice(tapUUID: UUID) throws {
        // Teams plays to the default output device, which is the headset once one is connected.
        let outputDevice: AudioObjectID = try readValue(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0)
        )
        let outputUID = try readString(outputDevice, kAudioDevicePropertyDeviceUID)
        outputDeviceName = (try? readString(outputDevice, kAudioObjectPropertyName)) ?? outputUID

        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "TeamsRecorderTap",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: tapUUID.uuidString,
            ]],
        ]
        try checkStatus(
            AudioHardwareCreateAggregateDevice(description as CFDictionary, &aggregateDeviceID),
            String(localized: "Aanmaken van aggregate device")
        )
    }
}

func aacSettings(for format: AVAudioFormat) -> [String: Any] {
    [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: format.sampleRate,
        AVNumberOfChannelsKey: format.channelCount,
        AVEncoderBitRateKey: 64_000 * Int(format.channelCount),
    ]
}
