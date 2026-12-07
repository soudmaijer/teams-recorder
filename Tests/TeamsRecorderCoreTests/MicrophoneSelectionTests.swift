import Testing
@testable import TeamsRecorderCore

struct MicrophoneSelectionTests {
    private let builtIn = InputDevice(uid: "builtin", name: "MacBook Pro-microfoon", isInUse: false)
    private let headset = InputDevice(uid: "bose", name: "Bose QC", isInUse: true)

    @Test func takesTheDeviceTeamsUses() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: nil, currentUID: nil, defaultUID: "builtin") == "bose")
    }

    @Test func yourChoiceWins() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: "builtin", currentUID: nil, defaultUID: nil) == "builtin")
    }

    @Test func aChoiceThatIsNotConnectedFallsBackToAutomatic() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: "gone", currentUID: nil, defaultUID: "builtin") == "bose")
    }

    @Test func keepsTheCurrentDeviceThatIsInUseByTheRecordingItself() {
        let recording = InputDevice(uid: "bose", name: "Bose QC", isInUse: true)
        #expect(MicrophoneSelection.choose(devices: [builtIn, recording], preferredUID: nil, currentUID: "bose", defaultUID: "builtin") == "bose")
    }

    @Test func followsTeamsToAnotherDevice() {
        let teamsNowOnBuiltIn = InputDevice(uid: "builtin", name: "MacBook Pro-microfoon", isInUse: true)
        #expect(MicrophoneSelection.choose(devices: [teamsNowOnBuiltIn, headset], preferredUID: nil, currentUID: "bose", defaultUID: nil) == "builtin")
    }

    @Test func usesTheMacInputWhenNothingIsInUse() {
        let idleHeadset = InputDevice(uid: "bose", name: "Bose QC", isInUse: false)
        #expect(MicrophoneSelection.choose(devices: [idleHeadset, builtIn], preferredUID: nil, currentUID: nil, defaultUID: "builtin") == "builtin")
    }
}
