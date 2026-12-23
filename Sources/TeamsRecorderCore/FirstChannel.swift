import AVFoundation

/// Reduces audio with more than two channels to its first channel.
///
/// With echo cancellation on, macOS can deliver a microphone with many channels: the first holds the
/// cleaned voice. Neither `AVAudioFormat` nor the AAC file accepts more than two without a layout.
public enum FirstChannel {
    /// The number of channels to store for a source with `count` channels.
    public static func storedChannels(for count: AVAudioChannelCount) -> AVAudioChannelCount {
        count > 2 ? 1 : count
    }

    /// Returns the buffer itself when it has one or two channels, and nil when it holds no float samples.
    public static func reduce(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        guard buffer.format.channelCount > 2 else { return buffer }
        guard let source = buffer.floatChannelData?[0],
              let mono = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: buffer.format.sampleRate, channels: 1, interleaved: false),
              let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: max(buffer.frameLength, 1)),
              let target = output.floatChannelData?[0]
        else { return nil }
        output.frameLength = buffer.frameLength
        for frame in 0..<Int(buffer.frameLength) {
            target[frame] = source[frame * buffer.stride]
        }
        return output
    }
}
