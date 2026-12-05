import AVFoundation
import Foundation

/// Records the default microphone to an AAC file.
final class MicrophoneRecorder {
    private let engine = AVAudioEngine()
    private var file: AVAudioFile?

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(outputURL: URL) throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        let audioFile = try AVAudioFile(
            forWriting: outputURL,
            settings: aacSettings(for: format),
            commonFormat: .pcmFormatFloat32,
            interleaved: format.isInterleaved
        )
        file = audioFile

        input.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            try? audioFile.write(from: buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        file = nil
    }
}
