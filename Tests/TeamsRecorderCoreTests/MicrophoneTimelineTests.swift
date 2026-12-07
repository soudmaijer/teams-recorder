import Testing
@testable import TeamsRecorderCore

struct MicrophoneTimelineTests {
    @Test func fillsTheTimeThatWasMissed() {
        let frames = MicrophoneTimeline.missingFrames(elapsedSeconds: 36, writtenFrames: 35 * 48_000, sampleRate: 48_000)
        #expect(frames == 48_000)
    }

    @Test func fillsNothingWhenTheFileIsAhead() {
        let frames = MicrophoneTimeline.missingFrames(elapsedSeconds: 10, writtenFrames: 11 * 48_000, sampleRate: 48_000)
        #expect(frames == 0)
    }
}
