import Foundation
import Testing
@testable import TeamsRecorderCore

struct InvitationTextTests {
    @Test func removesTheTeamsBlockBetweenRules() {
        let text = """
            Agenda:
            1. Intake oefenen voor Sanne de Boer
            2. Feedback

            ________________________________________________________________________________
            Microsoft Teams-vergadering
            Deelnemen: https://teams.microsoft.com/l/meetup-join/abc
            Vergader-ID: 123 456 789
            Wachtwoord: xyz
            ________________________________________________________________________________
            """
        #expect(InvitationText.cleaned(text) == "Agenda:\n1. Intake oefenen voor Sanne de Boer\n2. Feedback")
    }

    @Test func removesTeamsLinesWithoutRules() {
        let text = "Bespreken van module 2.\nJoin the meeting now https://teams.microsoft.com/l/x\nMeeting ID: 1 2 3\nPasscode: abc"
        #expect(InvitationText.cleaned(text) == "Bespreken van module 2.")
    }

    @Test func onlyTheTeamsBlockGivesNil() {
        #expect(InvitationText.cleaned("____________________\nMicrosoft Teams meeting\n____________________\r\n") == nil)
        #expect(InvitationText.cleaned(nil) == nil)
    }

    @Test func keepsOtherLinksAndCollapsesBlankLines() {
        #expect(InvitationText.cleaned("Slides: https://example.com/s\n\n\n\nTot dan") == "Slides: https://example.com/s\n\nTot dan")
    }

    @Test func promptTextIsCut() {
        let long = String(repeating: "a", count: InvitationText.promptLimit + 10)
        #expect(InvitationText.forPrompt(long).count == InvitationText.promptLimit + 1)
    }
}

struct InviteeRoleTests {
    private let json = #"""
        {"value":[{"subject":"Microservices","start":{"dateTime":"2026-12-14T10:30:00.0000000"},"end":{"dateTime":"2026-12-14T11:30:00.0000000"},
          "isOnlineMeeting":true,"organizer":{"emailAddress":{"name":"Mark Jansen","address":"mark@example.com"}},
          "body":{"contentType":"text","content":"Agenda: module 3\n____________________\nMicrosoft Teams meeting\n____________________"},
          "attendees":[
            {"type":"required","status":{"response":"accepted"},"emailAddress":{"name":"Sanne de Boer","address":"sanne@example.com"}},
            {"type":"optional","status":{"response":"tentativelyAccepted"},"emailAddress":{"name":"Lotte Visser","address":"lotte@example.com"}},
            {"type":"required","status":{"response":"none"},"emailAddress":{"name":"Pieter Smit","address":"pieter@example.com"}},
            {"type":"resource","status":{"response":"accepted"},"emailAddress":{"name":"Zaal 1","address":"zaal@example.com"}}]}]}
        """#

    @Test func readsRolesAnswersAndTheInvitationText() throws {
        let meeting = try #require(GraphMeetingMatcher.meetings(from: GraphEvent.parseList(Data(json.utf8))).first)
        #expect(meeting.notes == "Agenda: module 3")
        #expect(meeting.organizer?.response == .accepted)
        let byName = Dictionary(uniqueKeysWithValues: meeting.invitees.map { ($0.name, $0) })
        #expect(byName["Sanne de Boer"]?.role == .required)
        #expect(byName["Sanne de Boer"]?.response == .accepted)
        #expect(byName["Lotte Visser"]?.role == .optional)
        #expect(byName["Lotte Visser"]?.response == .tentative)
        #expect(byName["Pieter Smit"]?.response == Participant.Response.noResponse)
        #expect(byName["Zaal 1"] == nil)
    }

    @Test func asksGraphForTheBodyAsText() {
        #expect(GraphCalendar.preferHeader.value.contains(#"outlook.body-content-type="text""#))
        #expect(GraphCalendar.calendarViewURL(from: Date(), to: Date()).absoluteString.contains("attendees,body"))
    }

    @Test func groupsByRoleOnlyWhenSomeoneIsOptional() {
        let sanne = Participant(name: "Sanne de Boer", role: .required)
        let lotte = Participant(name: "Lotte Visser", role: .optional)
        #expect(InviteeGroups.grouped([sanne]) == [InviteeGroups.Group(role: nil, people: [sanne])])
        #expect(InviteeGroups.grouped([lotte, sanne]).map(\.role) == [.required, .optional])
    }

    @Test func samePersonWhateverTheRole() {
        #expect(Participant(name: "Mark Jansen", email: "m@x.nl", response: .accepted) == Participant(name: "Mark Jansen", email: "m@x.nl"))
    }

    @Test func promptMarksOptionalAndDeclined() {
        #expect(InviteeGroups.promptName(Participant(name: "Lotte Visser", role: .optional, response: .declined)) == "Lotte Visser (optioneel, afgewezen)")
        #expect(InviteeGroups.promptName(Participant(name: "Sanne de Boer", role: .required, response: .accepted)) == "Sanne de Boer")
    }

    @Test func oldRecordingsWithoutTheNewFieldsStillLoad() throws {
        let old = #"{"startedAt":0,"invitees":[{"name":"Sanne de Boer"}],"isAdHoc":false}"#
        let metadata = try JSONDecoder().decode(RecordingMetadata.self, from: Data(old.utf8))
        #expect(metadata.invitees.first?.role == nil)
        #expect(metadata.invitationText == nil)
    }

    @Test func linkingTakesTheInvitationTextAndItGoesIntoThePrompt() {
        var metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0))
        metadata.link(to: CalendarMeeting(title: "Intake", start: Date(), end: Date(), notes: "Agenda: intake oefenen"))
        #expect(metadata.invitationText == "Agenda: intake oefenen")
        let prompt = SummaryPrompt.messages(instructions: "x", metadata: metadata, transcript: "Ik: hallo")[1].content
        #expect(prompt.contains("Agenda: intake oefenen"))
        #expect(prompt.contains("niet wat er gezegd is"))
    }
}
