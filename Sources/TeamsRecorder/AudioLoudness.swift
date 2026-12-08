import AVFoundation

enum AudioLoudness {
    /// The loudness (RMS over all channels) of consecutive blocks of `blockSeconds`, from the start of the file.
    static func blocks(of file: AVAudioFile, blockSeconds: Double) throws -> [Float] {
        let format = file.processingFormat
        let blockFrames = AVAudioFrameCount(format.sampleRate * blockSeconds)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: blockFrames) else { return [] }
        file.framePosition = 0
        var loudness: [Float] = []
        while file.framePosition < file.length {
            try file.read(into: buffer, frameCount: blockFrames)
            guard buffer.frameLength > 0, let channels = buffer.floatChannelData else { break }
            var sum: Float = 0
            for channel in 0..<Int(format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) { sum += channels[channel][frame] * channels[channel][frame] }
            }
            loudness.append((sum / Float(Int(buffer.frameLength) * Int(format.channelCount))).squareRoot())
        }
        return loudness
    }
}
