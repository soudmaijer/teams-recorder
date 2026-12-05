import Foundation
import Testing
@testable import TeamsRecorderCore

struct CallStateMachineTests {
    let start = Date(timeIntervalSince1970: 1_000)

    @Test func startsCallWhenTeamsUsesMicrophone() {
        var machine = CallStateMachine(endGracePeriod: 10)
        #expect(machine.update(teamsUsesMicrophone: true, at: start) == .callStarted)
        #expect(machine.isInCall)
    }

    @Test func doesNotStartTwice() {
        var machine = CallStateMachine(endGracePeriod: 10)
        _ = machine.update(teamsUsesMicrophone: true, at: start)
        #expect(machine.update(teamsUsesMicrophone: true, at: start + 2) == nil)
    }

    @Test func ignoresIdleMicrophoneOutsideCall() {
        var machine = CallStateMachine(endGracePeriod: 10)
        #expect(machine.update(teamsUsesMicrophone: false, at: start) == nil)
        #expect(!machine.isInCall)
    }

    @Test func keepsCallDuringShortGap() {
        var machine = CallStateMachine(endGracePeriod: 10)
        _ = machine.update(teamsUsesMicrophone: true, at: start)
        #expect(machine.update(teamsUsesMicrophone: false, at: start + 9) == nil)
        #expect(machine.update(teamsUsesMicrophone: true, at: start + 11) == nil)
        #expect(machine.isInCall)
    }

    @Test func endsCallAfterGracePeriod() {
        var machine = CallStateMachine(endGracePeriod: 10)
        _ = machine.update(teamsUsesMicrophone: true, at: start)
        #expect(machine.update(teamsUsesMicrophone: false, at: start + 10) == .callEnded)
        #expect(!machine.isInCall)
    }

    @Test func endsOnlyOnce() {
        var machine = CallStateMachine(endGracePeriod: 10)
        _ = machine.update(teamsUsesMicrophone: true, at: start)
        _ = machine.update(teamsUsesMicrophone: false, at: start + 10)
        #expect(machine.update(teamsUsesMicrophone: false, at: start + 20) == nil)
    }
}
