import AVFoundation
import CoreAudio
import Foundation

/// Records the audio output of the given processes with a Core Audio process tap (macOS 14.2+).
/// Only the tapped processes are recorded, other system audio is not.
final class TeamsAudioTapRecorder {
    private let ioQueue = DispatchQueue(label: "TeamsAudioTapRecorder.io")
    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var file: AVAudioFile?

    func start(processObjectIDs: [AudioObjectID], outputURL: URL) throws {
        let tapDescription = CATapDescription(stereoMixdownOfProcesses: processObjectIDs)
        tapDescription.uuid = UUID()
        tapDescription.muteBehavior = .unmuted
        tapDescription.isPrivate = true
        try checkStatus(AudioHardwareCreateProcessTap(tapDescription, &tapID), String(localized: "Aanmaken van process tap"))

        var streamDescription: AudioStreamBasicDescription = try readValue(
            tapID, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription()
        )
        guard let format = AVAudioFormat(streamDescription: &streamDescription) else {
            throw CoreAudioError(status: -1, operation: String(localized: "Lezen van tap-formaat"))
        }

        try createAggregateDevice(tapUUID: tapDescription.uuid)

        let audioFile = try AVAudioFile(
            forWriting: outputURL,
            settings: aacSettings(for: format),
            commonFormat: .pcmFormatFloat32,
            interleaved: format.isInterleaved
        )
        file = audioFile

        try checkStatus(
            AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateDeviceID, ioQueue) { _, inputData, _, _, _ in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: inputData, deallocator: nil) else {
                    return
                }
                try? audioFile.write(from: buffer)
            },
            String(localized: "Aanmaken van IO-proc")
        )
        try checkStatus(AudioDeviceStart(aggregateDeviceID, ioProcID), String(localized: "Starten van tap-opname"))
    }

    func stop() {
        if aggregateDeviceID != kAudioObjectUnknown {
            AudioDeviceStop(aggregateDeviceID, ioProcID)
            if let ioProcID { AudioDeviceDestroyIOProcID(aggregateDeviceID, ioProcID) }
            AudioHardwareDestroyAggregateDevice(aggregateDeviceID)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
        }
        // Wait for the last buffer write, then release the file so it is finalized.
        ioQueue.sync { file = nil }
        ioProcID = nil
        aggregateDeviceID = AudioObjectID(kAudioObjectUnknown)
        tapID = AudioObjectID(kAudioObjectUnknown)
    }

    private func createAggregateDevice(tapUUID: UUID) throws {
        let outputDevice: AudioObjectID = try readValue(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultSystemOutputDevice, initial: AudioObjectID(0)
        )
        let outputUID = try readString(outputDevice, kAudioDevicePropertyDeviceUID)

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
