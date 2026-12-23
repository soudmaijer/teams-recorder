import Testing
@testable import TeamsRecorderCore

struct SilenceTrimTests {
    private let speech: Float = 0.1   // -20 dB
    private let roomNoise: Float = 0.001  // -60 dB

    @Test func findsTheSoundBetweenSilence() {
        let blocks = Array(repeating: roomNoise, count: 50) + Array(repeating: speech, count: 20) + Array(repeating: roomNoise, count: 30)
        #expect(SilenceTrim.soundSpan(blockLoudness: blocks, blockSeconds: 0.1) == 5.0...7.0)
    }

    @Test func aSilentTrackHasNoSound() {
        #expect(SilenceTrim.soundSpan(blockLoudness: Array(repeating: roomNoise, count: 100), blockSeconds: 0.1) == nil)
    }

    @Test func cutsTheSameAmountFromBothTracksWithAMargin() {
        // Others speak from 30 s, I speak from 40 s until 100 s, in a recording of 130 s.
        let others: ClosedRange<Double> = 30...90
        let me: ClosedRange<Double> = 40...100
        #expect(SilenceTrim.keptRange(spans: [others, me], duration: 130) == 29...101)
    }

    @Test func keepsASilentMeetingWhole() {
        #expect(SilenceTrim.keptRange(spans: [nil, nil], duration: 60) == nil)
    }

    @Test func oneSilentTrackFollowsTheOther() {
        #expect(SilenceTrim.keptRange(spans: [nil, 10...50], duration: 60) == 9...51)
    }

    @Test func aTrackThatStoppedEarlyDoesNotShortenTheOther() {
        // The microphone stopped at 600 s; the others spoke until 3590 s.
        #expect(SilenceTrim.keptRange(spans: [10...3590, 12...600], duration: 3600) == 9...3591)
    }

    @Test func doesNotRewriteForASmallTrim() {
        #expect(SilenceTrim.keptRange(spans: [0.5...59.5], duration: 60) == nil)
    }

    @Test func neverCutsBeyondTheRecording() {
        #expect(SilenceTrim.keptRange(spans: [0.2...40], duration: 60) == 0...41)
    }
}
