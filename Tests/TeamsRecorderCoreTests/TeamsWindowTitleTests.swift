import Foundation
import Testing
@testable import TeamsRecorderCore

struct TeamsWindowTitleTests {
    @Test func picksMeetingWindowAndStripsSuffix() {
        let titles = ["Chat | Microsoft Teams", "Sprint review | Microsoft Teams"]
        #expect(TeamsWindowTitle.meetingTitle(from: titles) == "Sprint review")
    }

    @Test func returnsNilWithOnlyGenericWindows() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Microsoft Teams", "Agenda | Microsoft Teams", ""]) == nil)
    }

    @Test func keepsTitleWithoutSuffix() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Klantoverleg Acme"]) == "Klantoverleg Acme")
    }

    @Test func skipsJoinScreen() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Deelnemen aan vergadering | Microsoft Teams"]) == nil)
        #expect(TeamsWindowTitle.meetingTitle(from: ["Join meeting | Microsoft Teams", "Klantoverleg"]) == "Klantoverleg")
    }

    @Test func stripsCompactMeetingViewPrefix() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Compacte weergave van vergadering | Optie OV"]) == "Optie OV")
        #expect(TeamsWindowTitle.meetingTitle(from: ["Compact meeting view | Sprint review"]) == "Sprint review")
    }

    @Test func oldAdHocRecordingDropsJoinScreenTitle() throws {
        let json = #"{"startedAt":0,"title":"Deelnemen aan vergadering","isAdHoc":true}"#
        let metadata = try JSONDecoder().decode(RecordingMetadata.self, from: Data(json.utf8))
        #expect(metadata.title == nil)
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan").others == nil)
    }
}
