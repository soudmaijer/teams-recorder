import AVFoundation
import Testing
@testable import TeamsRecorderCore

@Suite struct FirstChannelTests {
    private func buffer(channels: UInt32, interleaved: Bool = false) throws -> AVAudioPCMBuffer {
        let layout = try #require(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channels))
        let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 44_100, interleaved: interleaved, channelLayout: layout)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4))
        buffer.frameLength = 4
        let data = try #require(buffer.floatChannelData)
        for channel in 0..<Int(channels) {
            for frame in 0..<4 { data[channel][frame * buffer.stride] = Float(channel * 10 + frame) }
        }
        return buffer
    }

    @Test(arguments: [false, true])
    func keepsOnlyTheFirstOfManyChannels(interleaved: Bool) throws {
        let reduced = try #require(FirstChannel.reduce(buffer(channels: 9, interleaved: interleaved)))
        let samples = try #require(reduced.floatChannelData?[0])
        #expect(reduced.format.channelCount == 1)
        #expect(reduced.format.sampleRate == 44_100)
        #expect((0..<Int(reduced.frameLength)).map { samples[$0] } == [0, 1, 2, 3])
    }

    @Test func leavesStereoAlone() throws {
        let stereo = try buffer(channels: 2)
        #expect(FirstChannel.reduce(stereo) === stereo)
    }

    @Test func storesOneChannelAboveTwo() {
        #expect([1, 2, 3, 9].map { FirstChannel.storedChannels(for: $0) } == [1, 2, 1, 1])
    }
}
