import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerNamesSavingTests {
    private func metadata(_ names: [String: String]? = nil) -> RecordingMetadata {
        var metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0))
        metadata.speakerNames = names
        return metadata
    }

    @Test func emptySecondSpeakerKeepsTheFirstName() {
        var m = metadata()
        m.setSpeakerNames([1: "Mark Jansen", 2: ""])
        #expect(m.speakerNames == ["1": "Mark Jansen"])
    }

    @Test func emptyNameGoesBackToTheNumber() {
        var m = metadata(["1": "Mark Jansen", "2": "Sanne"])
        m.setSpeakerNames([1: "  ", 2: "Sanne de Boer"])
        #expect(m.speakerNames == ["2": "Sanne de Boer"])
    }

    @Test func allEmptyLeavesNoNames() {
        var m = metadata(["1": "Mark Jansen"])
        m.setSpeakerNames([1: ""])
        #expect(m.speakerNames == nil)
    }
}
