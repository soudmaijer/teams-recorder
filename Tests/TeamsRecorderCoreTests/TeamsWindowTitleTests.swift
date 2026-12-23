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

    @Test func aChatInTheMainWindowIsNotTheMeeting() {
        let titles = ["Chat | Sanne de Boer | Microsoft Teams", "Sprint review | Microsoft Teams"]
        #expect(TeamsWindowTitle.meetingTitle(from: titles) == "Sprint review")
        #expect(TeamsWindowTitle.meetingTitle(from: ["Chat | Sanne de Boer | Microsoft Teams"]) == nil)
    }

    @Test func skipsJoinScreen() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Deelnemen aan vergadering | Microsoft Teams"]) == nil)
        #expect(TeamsWindowTitle.meetingTitle(from: ["Join meeting | Microsoft Teams", "Klantoverleg"]) == "Klantoverleg")
    }

    @Test func skipsDefaultMeetingName() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Microsoft Teams-vergadering | Microsoft Teams"]) == nil)
        #expect(TeamsWindowTitle.meetingTitle(from: ["Microsoft Teams meeting"]) == nil)
    }

    @Test func defaultMeetingNameStillMatchesTheRunningMeeting() {
        let start = Date(timeIntervalSince1970: 1_000_000)
        let intake = CalendarMeeting(title: "Intake oefenen", start: start, end: start.addingTimeInterval(3600),
                                     organizer: nil, invitees: [], isTeamsMeeting: true, joinURL: nil)
        let title = TeamsWindowTitle.meetingTitle(from: ["Microsoft Teams-vergadering | Microsoft Teams"])
        let match = MeetingMatcher.match([intake], callStart: start.addingTimeInterval(240), teamsTitle: title)
        #expect(match?.title == "Intake oefenen")
    }

    @Test func stripsCompactMeetingViewPrefix() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Compacte weergave van vergadering | Optie OV"]) == "Optie OV")
        #expect(TeamsWindowTitle.meetingTitle(from: ["Compact meeting view | Sprint review"]) == "Sprint review")
    }

    @Test func oldAdHocRecordingDropsJoinScreenTitle() throws {
        let json = #"{"startedAt":0,"title":"Deelnemen aan vergadering","isAdHoc":true}"#
        let metadata = try JSONDecoder().decode(RecordingMetadata.self, from: Data(json.utf8))
        #expect(metadata.title == nil)
        #expect(SpeakerNames.forMeeting(metadata, myName: "Sanne").others == nil)
    }
}
