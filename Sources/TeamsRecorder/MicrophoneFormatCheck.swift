import AVFoundation
import TeamsRecorderCore

/// Writes made-up audio in the formats a microphone can report to a real audio file and reads it back.
/// Run with `TeamsRecorder --check-audio-formats`. No microphone, no permissions.
enum MicrophoneFormatCheck {
    static func run() -> Never {
        do {
            for channels: UInt32 in [1, 2, 3, 9] {
                for sampleRate in [16_000.0, 44_100, 48_000] {
                    try check(channels: channels, sampleRate: sampleRate)
                }
            }
            try checkSilentReplacement()
            print("Audio format check passed")
            exit(0)
        } catch {
            print("Audio format check failed: \(error)")
            exit(1)
        }
    }

    /// The call started this long before the first audio: the file must begin with that much silence.
    private static let secondsLate = 1.0

    /// A new microphone that delivers nothing must be noticed, also while the old one goes on.
    private static func checkSilentReplacement() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FormatCheck-\(UUID().uuidString).aac")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let file = try ContinuousAudioFile(outputURL: url, format: format, startedAt: Date(), logCategory: "check", onLevel: { _ in })
        defer { file.close() }
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 480)!
        buffer.frameLength = 480
        file.expect(source: 1)
        file.write(buffer, from: 1)
        file.expect(source: 2)
        Thread.sleep(forTimeInterval: 0.2)
        file.write(buffer, from: 1)
        guard file.secondsWithoutAudio >= 0.2 else { throw Failure(message: "a silent new microphone goes unnoticed") }
        file.write(buffer, from: 2)
        guard file.secondsWithoutAudio < 0.1 else { throw Failure(message: "a new microphone that delivers counts as silent") }
    }

    private struct Failure: Error { let message: String }

    private static func check(channels: UInt32, sampleRate: Double) throws {
        let name = "\(channels) channels, \(Int(sampleRate)) Hz"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("FormatCheck-\(UUID().uuidString).aac")
        defer { try? FileManager.default.removeItem(at: url) }
        guard let layout = AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channels) else {
            throw Failure(message: "\(name): no layout")
        }
        let format = channels > 2
            ? AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, interleaved: false, channelLayout: layout)
            : AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: channels)!
        // The file is only complete once every reference to it is gone, hence the pool.
        try autoreleasepool {
        let file = try ContinuousAudioFile(outputURL: url, format: format, startedAt: Date().addingTimeInterval(-secondsLate), logCategory: "check", onLevel: { _ in })
        file.expect(source: 1)
        // Two seconds of a 440 Hz tone, in blocks of a tenth of a second.
        let frames = AVAudioFrameCount(sampleRate / 10)
        for block in 0..<20 {
            guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData else {
                throw Failure(message: "\(name): no buffer")
            }
            buffer.frameLength = frames
            for frame in 0..<Int(frames) {
                let time = Double(block * Int(frames) + frame) / sampleRate
                for channel in 0..<Int(channels) { data[channel][frame] = Float(0.5 * sin(2 * .pi * 440 * time)) }
            }
            file.write(buffer, from: 1)
        }
        file.close()
        }

        let written = try AVAudioFile(forReading: url)
        guard let content = AVAudioPCMBuffer(pcmFormat: written.processingFormat, frameCapacity: 200_000) else {
            throw Failure(message: "\(name): cannot read back")
        }
        try written.read(into: content)
        let seconds = Double(content.frameLength) / written.processingFormat.sampleRate
        let peak = (0..<Int(content.frameLength)).map { abs(content.floatChannelData![0][$0]) }.max() ?? 0
        // Half a second in, the call has started but the microphone has not.
        let early = abs(content.floatChannelData![0][Int(written.processingFormat.sampleRate / 2)])
        guard abs(seconds - 2 - secondsLate) < 0.3, peak > 0.3, early < 0.01 else {
            throw Failure(message: "\(name): \(seconds) s, peak \(peak), early sound \(early)")
        }
    }
}
