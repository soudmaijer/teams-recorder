import Testing
@testable import TeamsRecorderCore

struct AudioLevelTests {
    private func meter(_ samples: [Float]) -> Float {
        samples.withUnsafeBufferPointer { AudioLevel.meter($0) }
    }

    @Test func silenceIsZero() {
        #expect(meter([0, 0, 0, 0]) == 0)
        #expect(meter([]) == 0)
    }

    @Test func fullScaleIsOne() {
        #expect(meter([1, -1, 1, -1]) == 1)
    }

    @Test func halfwayOnTheDecibelScale() {
        // 0.001 is -60 dB (nothing), 0.0316 is -30 dB (half).
        #expect(meter([0.001, -0.001]) == 0)
        #expect(abs(meter([0.0316, -0.0316]) - 0.5) < 0.01)
    }
}
