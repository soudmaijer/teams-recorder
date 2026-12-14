import AVFoundation
import TeamsRecorderCore

/// Reads a recording's track as an `AudioEnvelope`: converted to 8 kHz mono and read in chunks of
/// a few seconds, so an hour of audio is never in memory at once.
enum EchoEnvelopeReader {
    struct Failure: LocalizedError {
        let message: String
        var errorDescription: String? { message }
    }

    /// Input frames read per chunk.
    private static let chunkFrames: AVAudioFrameCount = 48_000 * 4

    static func envelope(of url: URL) throws -> AudioEnvelope {
        let file = try AVAudioFile(forReading: url)
        guard let target = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: AudioEnvelope.sampleRate, channels: 1, interleaved: false),
              let converter = AVAudioConverter(from: file.processingFormat, to: target),
              let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: chunkFrames) else {
            throw Failure(message: "Cannot convert \(url.lastPathComponent) to 8 kHz mono")
        }
        let outputCapacity = AVAudioFrameCount(Double(chunkFrames) * AudioEnvelope.sampleRate / file.processingFormat.sampleRate) + 1024
        guard let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: outputCapacity) else {
            throw Failure(message: "Cannot allocate a buffer for \(url.lastPathComponent)")
        }
        let source = ChunkSource(file: file, buffer: input)
        var envelope = AudioEnvelope()
        while true {
            output.frameLength = 0
            var conversionError: NSError?
            let status = converter.convert(to: output, error: &conversionError) { _, outStatus in
                source.next(outStatus)
            }
            if let failure = source.error ?? conversionError { throw failure }
            if status == .error { throw Failure(message: "Converting \(url.lastPathComponent) failed") }
            if output.frameLength > 0, let samples = output.floatChannelData?[0] {
                envelope.append(Array(UnsafeBufferPointer(start: samples, count: Int(output.frameLength))))
            }
            if status == .endOfStream || (status == .inputRanDry && source.isFinished) { break }
        }
        return envelope
    }

    /// Hands the converter one chunk of the file per call. Used only on the thread that reads.
    private final class ChunkSource: @unchecked Sendable {
        let file: AVAudioFile
        let buffer: AVAudioPCMBuffer
        private(set) var isFinished = false
        private(set) var error: Error?

        init(file: AVAudioFile, buffer: AVAudioPCMBuffer) {
            self.file = file
            self.buffer = buffer
        }

        func next(_ status: UnsafeMutablePointer<AVAudioConverterInputStatus>) -> AVAudioBuffer? {
            guard !isFinished, file.framePosition < file.length else {
                isFinished = true
                status.pointee = .endOfStream
                return nil
            }
            do {
                try file.read(into: buffer, frameCount: buffer.frameCapacity)
            } catch {
                self.error = error
                isFinished = true
                status.pointee = .endOfStream
                return nil
            }
            guard buffer.frameLength > 0 else {
                isFinished = true
                status.pointee = .endOfStream
                return nil
            }
            status.pointee = .haveData
            return buffer
        }
    }
}
