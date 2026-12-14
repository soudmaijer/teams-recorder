import Foundation
import Testing
@testable import TeamsRecorderCore

struct MicrophoneSelectionTests {
    private let builtIn = InputDevice(uid: "builtin", name: "MacBook Pro-microfoon", isUsedByTeams: false)
    private let headset = InputDevice(uid: "bose", name: "Bose QC", isUsedByTeams: true)

    @Test func takesTheDeviceTeamsUses() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: nil, currentUID: nil, defaultUID: "builtin") == "bose")
    }

    @Test func yourChoiceWins() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: "builtin", currentUID: nil, defaultUID: nil) == "builtin")
    }

    @Test func aChoiceThatIsNotConnectedFallsBackToAutomatic() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: "gone", currentUID: nil, defaultUID: "builtin") == "bose")
    }

    @Test func keepsTheDeviceTeamsUsesWhileRecordingIt() {
        #expect(MicrophoneSelection.choose(devices: [builtIn, headset], preferredUID: nil, currentUID: "bose", defaultUID: "builtin") == "bose")
    }

    @Test func followsTeamsToAnotherDevice() {
        let teamsNowOnBuiltIn = InputDevice(uid: "builtin", name: "MacBook Pro-microfoon", isUsedByTeams: true)
        let idleHeadset = InputDevice(uid: "bose", name: "Bose QC", isUsedByTeams: false)
        #expect(MicrophoneSelection.choose(devices: [teamsNowOnBuiltIn, idleHeadset], preferredUID: nil, currentUID: "bose", defaultUID: nil) == "builtin")
    }

    /// Teams plays to the headset, so its microphone runs in call mode too. Only the device Teams
    /// records from counts, so the recording stays on the built-in microphone.
    @Test func staysOnTheBuiltInMicrophoneWhileTeamsPlaysToTheHeadset() {
        let teamsOnBuiltIn = InputDevice(uid: "builtin", name: "MacBook Pro-microfoon", isUsedByTeams: true)
        let headsetInCallMode = InputDevice(uid: "bose", name: "Bose QC", isUsedByTeams: false)
        #expect(MicrophoneSelection.choose(devices: [headsetInCallMode, teamsOnBuiltIn], preferredUID: nil, currentUID: "builtin", defaultUID: "bose") == "builtin")
    }

    @Test func keepsTheCurrentDeviceWhenTeamsRecordsNothing() {
        let idleHeadset = InputDevice(uid: "bose", name: "Bose QC", isUsedByTeams: false)
        #expect(MicrophoneSelection.choose(devices: [idleHeadset, builtIn], preferredUID: nil, currentUID: "bose", defaultUID: "builtin") == "bose")
    }

    @Test func usesTheMacInputWhenTeamsRecordsNothing() {
        let idleHeadset = InputDevice(uid: "bose", name: "Bose QC", isUsedByTeams: false)
        #expect(MicrophoneSelection.choose(devices: [idleHeadset, builtIn], preferredUID: nil, currentUID: nil, defaultUID: "builtin") == "builtin")
    }
}

struct EchoCancellationPreferenceTests {
    @Test func isOnByDefaultAndFollowsTheSetting() throws {
        let defaults = try #require(UserDefaults(suiteName: "echo-test-\(UUID().uuidString)"))
        #expect(MicrophonePreference(defaults: defaults).echoCancellation)
        defaults.set(false, forKey: MicrophonePreference.echoCancellationKey)
        #expect(!MicrophonePreference(defaults: defaults).echoCancellation)
    }
}
