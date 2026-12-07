import Testing
@testable import TeamsRecorderCore

struct SampleRateCheckTests {
    /// Feeds buffers of 512 frames at `rate` for four seconds and returns what the check decides.
    private func check(declared: Double, real rate: Double) -> Double? {
        var check = SampleRateCheck(declaredRate: declared)
        let interval = 512 / rate
        var result: Double?
        for index in 0..<Int(4 / interval) {
            if let corrected = check.record(frames: 512, at: Double(index) * interval) { result = corrected }
        }
        return result
    }

    @Test func findsAHeadsetInCallModeLabelledAs48kHz() {
        #expect(check(declared: 48_000, real: 16_000) == 16_000)
        #expect(check(declared: 48_000, real: 24_000) == 24_000)
    }

    @Test func acceptsARateThatMatchesTheLabel() {
        #expect(check(declared: 48_000, real: 48_000) == nil)
        #expect(check(declared: 48_000, real: 47_000) == nil)
    }

    @Test func reportsTheSameRateOnlyOnce() {
        var check = SampleRateCheck(declaredRate: 48_000)
        var answers = 0
        for index in 0..<2_000 where check.record(frames: 160, at: Double(index) * 0.01) != nil { answers += 1 }
        #expect(answers == 1)
        #expect(check.currentRate == 16_000)
    }

    /// A headset switches from call mode (16 kHz) back to music mode (48 kHz) during the call.
    @Test func followsARateChangeDuringTheCall() {
        var check = SampleRateCheck(declaredRate: 48_000)
        var answers: [Double] = []
        var time = 0.0
        for rate in [16_000.0, 48_000.0] {
            let interval = 480 / rate
            for _ in 0..<Int(10 / interval) {
                if let corrected = check.record(frames: 480, at: time) { answers.append(corrected) }
                time += interval
            }
        }
        #expect(answers.first == 16_000)
        #expect(answers.last == 48_000)
        #expect(check.currentRate == 48_000)
    }
}
