import AVFoundation
import Foundation
import ObjCExceptions
import Testing

struct ObjCExceptionTests {
    /// AVAudioEngine raises Objective-C exceptions, which Swift cannot catch. Without ObjCTry this test aborts.
    @Test func tapExceptionBecomesError() {
        let engine = AVAudioEngine()
        let player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let mismatched = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)
        var error: NSError?

        let installed = ObjCTry({
            player.installTap(onBus: 0, bufferSize: 4096, format: mismatched) { _, _ in }
            player.installTap(onBus: 0, bufferSize: 4096, format: mismatched) { _, _ in }
        }, &error)

        #expect(!installed)
        #expect(error?.localizedDescription.isEmpty == false)
    }

    @Test func succeedsWithoutException() {
        var error: NSError?
        #expect(ObjCTry({}, &error))
        #expect(error == nil)
    }
}
