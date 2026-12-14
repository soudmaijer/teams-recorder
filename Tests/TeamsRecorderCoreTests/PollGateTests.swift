import Testing
@testable import TeamsRecorderCore

struct PollGateTests {
    @Test func theFirstPollStarts() {
        var gate = PollGate()
        let started = gate.tryStart()
        #expect(started)
        #expect(gate.isRunning)
    }

    @Test func skipsATickWhileThePreviousPollRuns() {
        var gate = PollGate()
        _ = gate.tryStart()
        let started = gate.tryStart()
        #expect(!started)
    }

    @Test func startsAgainAfterThePreviousPollFinished() {
        var gate = PollGate()
        _ = gate.tryStart()
        gate.finish()
        let started = gate.tryStart()
        #expect(started)
    }
}
