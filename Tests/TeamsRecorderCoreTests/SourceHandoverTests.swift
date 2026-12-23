import Testing
@testable import TeamsRecorderCore

struct SourceHandoverTests {
    @Test func theFirstSourceIsWrittenAtOnceAndReportsItsFirstAudio() {
        var handover = SourceHandover()
        handover.expect(1)
        #expect(handover.isWaiting)
        #expect(handover.decide(for: 1) == .tookOver(previous: nil))
        #expect(!handover.isWaiting)
        #expect(handover.decide(for: 1) == .write)
    }

    @Test func theOldMicrophoneKeepsRecordingUntilTheNewOneDelivers() {
        var handover = SourceHandover()
        handover.expect(1)
        _ = handover.decide(for: 1)
        handover.expect(2)
        // The headset is still starting: the built-in microphone fills the time.
        #expect(handover.decide(for: 1) == .write)
        #expect(handover.decide(for: 1) == .write)
        #expect(handover.isWaiting)
        #expect(handover.decide(for: 2) == .tookOver(previous: 1))
        #expect(handover.decide(for: 2) == .write)
    }

    @Test func dropsTheOldMicrophoneAfterTheSwitch() {
        var handover = SourceHandover()
        handover.expect(1)
        _ = handover.decide(for: 1)
        handover.expect(2)
        _ = handover.decide(for: 2)
        // A buffer that was already on its way from the old engine.
        #expect(handover.decide(for: 1) == .drop)
    }

    @Test func aNewerSwitchReplacesOneThatNeverDelivered() {
        var handover = SourceHandover()
        handover.expect(1)
        _ = handover.decide(for: 1)
        handover.expect(2)
        handover.expect(3)
        #expect(handover.decide(for: 2) == .drop)
        #expect(handover.decide(for: 1) == .write)
        #expect(handover.decide(for: 3) == .tookOver(previous: 1))
    }

    @Test func takesOverWhenTheOldMicrophoneIsGone() {
        var handover = SourceHandover()
        handover.expect(1)
        _ = handover.decide(for: 1)
        handover.expect(2)
        // The headset was unplugged: source 1 delivers nothing any more.
        #expect(handover.decide(for: 2) == .tookOver(previous: 1))
    }
}
