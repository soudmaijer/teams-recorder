import Foundation
import Testing
@testable import TeamsRecorderCore

struct GraphCalendarTests {
    private func data(_ text: String) -> Data { Data(text.utf8) }
    private func utc(_ text: String) -> Date { ISO8601DateFormatter().date(from: text)! }

    private let sprintReview = #"""
    {"subject":"  Sprint review ","isOnlineMeeting":true,"isCancelled":false,
     "start":{"dateTime":"2026-12-08T09:30:00.0000000","timeZone":"UTC"},
     "end":{"dateTime":"2026-12-08T10:30:00.0000000","timeZone":"UTC"},
     "responseStatus":{"response":"accepted"},
     "organizer":{"emailAddress":{"name":"Sanne de Boer","address":"sanne@contoso.nl"}},
     "attendees":[
       {"type":"required","emailAddress":{"name":"Sanne de Boer","address":"sanne@contoso.nl"}},
       {"type":"optional","emailAddress":{"name":"Jarno","address":"jarno@contoso.nl"}},
       {"type":"resource","emailAddress":{"name":"Zaal 4","address":"zaal4@contoso.nl"}}
     ]}
    """#

    // MARK: Parsing

    @Test func parsesAnEvent() throws {
        let event = try #require(GraphEvent.parseList(data(#"{"value":[\#(sprintReview)]}"#)).first)
        #expect(event.subject == "Sprint review")
        #expect(event.start == utc("2026-12-08T09:30:00Z"))
        #expect(event.end == utc("2026-12-08T10:30:00Z"))
        #expect(event.isOnlineMeeting)
        #expect(!event.isDeclined && !event.isCancelled && !event.isAllDay)
        #expect(event.attendees.map(\.kind) == [.required, .optional, .resource])
    }

    @Test func peopleListTheOrganizerOnceAndNoRooms() throws {
        let event = try #require(GraphEvent.parseList(data(#"{"value":[\#(sprintReview)]}"#)).first)
        #expect(event.people.map(\.name) == ["Sanne de Boer", "Jarno"])
    }

    @Test func organizerIsAddedWhenNotInvited() {
        let organizer = GraphAttendee(name: "Me", email: "me@contoso.nl", kind: .required)
        let event = GraphEvent(subject: "x", start: nil, organizer: organizer, attendees: [GraphAttendee(name: "Jarno", email: "j@contoso.nl", kind: .required)])
        #expect(event.people.map(\.name) == ["Me", "Jarno"])
    }

    @Test func readsDeclinedAndCancelled() throws {
        let body = #"{"value":[{"subject":"a","responseStatus":{"response":"declined"},"isCancelled":true,"isAllDay":true}]}"#
        let event = try #require(GraphEvent.parseList(data(body)).first)
        #expect(event.isDeclined && event.isCancelled && event.isAllDay)
        #expect(event.start == nil)
    }

    @Test func attendeeWithoutNameUsesTheEmailAndWithoutBothIsDropped() throws {
        let body = #"{"value":[{"subject":"a","attendees":[{"type":"required","emailAddress":{"address":"x@contoso.nl"}},{"type":"required","emailAddress":{}}]}]}"#
        let event = try #require(GraphEvent.parseList(data(body)).first)
        #expect(event.attendees.map(\.name) == ["x@contoso.nl"])
    }

    @Test func rejectsAResponseWithoutValue() {
        #expect(throws: GraphError.self) { try GraphEvent.parseList(Data("{}".utf8)) }
    }

    // MARK: Requests

    @Test func calendarViewCoversOneLocalDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        let url = GraphCalendar.calendarViewURL(day: utc("2026-12-08T11:00:00Z"), calendar: calendar)
        let items = Dictionary(uniqueKeysWithValues: (URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        #expect(url.path == "/v1.0/me/calendarView")
        #expect(items["startDateTime"] == "2026-12-07T23:00:00Z")
        #expect(items["endDateTime"] == "2026-12-08T23:00:00Z")
        for field in ["end", "isCancelled", "responseStatus", "organizer", "attendees"] {
            #expect(items["$select"]?.contains(field) == true)
        }
    }

    @Test func asksForUTC() {
        #expect(GraphCalendar.preferHeader.field == "Prefer")
        #expect(GraphCalendar.preferHeader.value.hasPrefix(#"outlook.timezone="UTC""#))
    }

    // MARK: Paging

    @Test func followsNextLinkUntilItIsGone() async throws {
        let pages = [
            #"{"value":[{"subject":"a"}],"@odata.nextLink":"https://graph.microsoft.com/next"}"#,
            #"{"value":[{"subject":"b"}]}"#,
        ]
        var calls = 0
        let events = try await GraphCalendar.fetchAll(URL(string: "https://graph.microsoft.com/first")!) { _ in
            defer { calls += 1 }
            return Data(pages[calls].utf8)
        }
        #expect(events.map(\.subject) == ["a", "b"])
        #expect(calls == 2)
    }

    @Test func stopsAtThePageLimit() async throws {
        var calls = 0
        let events = try await GraphCalendar.fetchAll(URL(string: "https://graph.microsoft.com/first")!) { _ in
            calls += 1
            return Data(#"{"value":[{"subject":"a"}],"@odata.nextLink":"https://graph.microsoft.com/next"}"#.utf8)
        }
        #expect(calls == GraphCalendar.pageLimit)
        #expect(events.count == GraphCalendar.pageLimit)
    }

    // MARK: Matching

    private let callStart = ISO8601DateFormatter().date(from: "2026-12-08T09:28:00Z")!
    private let two = [GraphAttendee(name: "Sanne", email: "s@c.nl", kind: .required), GraphAttendee(name: "Jarno", email: "j@c.nl", kind: .required)]

    private func event(_ subject: String, start: String = "2026-12-08T09:30:00Z", end: String? = "2026-12-08T10:30:00Z",
                       people: [GraphAttendee]? = nil, cancelled: Bool = false, declined: Bool = false, allDay: Bool = false) -> GraphEvent {
        GraphEvent(subject: subject, start: utc(start), end: end.map(utc), isAllDay: allDay, isCancelled: cancelled, isDeclined: declined,
                   organizer: (people ?? two).first, attendees: Array((people ?? two).dropFirst()))
    }

    @Test func matchesTheOnlyRunningMeetingWithoutATitle() throws {
        let meeting = try #require(GraphMeetingMatcher.match([event("Sprint review")], callStart: callStart, teamsTitle: nil))
        #expect(meeting.title == "Sprint review")
        #expect(meeting.organizer?.name == "Sanne")
        #expect(meeting.invitees.map(\.name) == ["Jarno"])
    }

    @Test func twoRunningMeetingsNeedTheTeamsTitle() {
        let events = [event("Sprint review"), event("Klantoverleg Acme")]
        #expect(GraphMeetingMatcher.match(events, callStart: callStart, teamsTitle: nil) == nil)
        #expect(GraphMeetingMatcher.match(events, callStart: callStart, teamsTitle: "klantoverleg  ACME")?.title == "Klantoverleg Acme")
    }

    @Test func titleMayContainTheSubjectOrTheOtherWayAround() {
        #expect(GraphMeetingMatcher.match([event("Sprint review")], callStart: callStart, teamsTitle: "Sprint review | Q4")?.title == "Sprint review")
        #expect(GraphMeetingMatcher.match([event("Sprint review Q4")], callStart: callStart, teamsTitle: "Sprint review")?.title == "Sprint review Q4")
    }

    @Test func shortTextsOnlyMatchExactly() {
        #expect(GraphMeetingMatcher.match([event("Syn met Jarno")], callStart: callStart, teamsTitle: "Syn") == nil)
        #expect(GraphMeetingMatcher.match([event("Syn")], callStart: callStart, teamsTitle: "syn")?.title == "Syn")
    }

    @Test func aTitleThatMatchesNothingGivesNoMeeting() {
        #expect(GraphMeetingMatcher.match([event("Sprint review")], callStart: callStart, teamsTitle: "My meeting blabla") == nil)
    }

    @Test func skipsCancelledDeclinedAllDayAndSoloEvents() {
        let solo = [GraphAttendee(name: "Me", email: "m@c.nl", kind: .required), GraphAttendee(name: "Zaal", email: "z@c.nl", kind: .resource)]
        for skipped in [event("a", cancelled: true), event("a", declined: true), event("a", allDay: true), event("a", people: solo)] {
            #expect(GraphMeetingMatcher.match([skipped], callStart: callStart, teamsTitle: nil) == nil)
        }
    }

    @Test func allowsJoiningFifteenMinutesEarly() {
        #expect(GraphMeetingMatcher.match([event("a", start: "2026-12-08T09:43:00Z", end: nil)], callStart: callStart, teamsTitle: nil) != nil)
        #expect(GraphMeetingMatcher.match([event("a", start: "2026-12-08T09:44:00Z", end: nil)], callStart: callStart, teamsTitle: nil) == nil)
    }

    @Test func aMeetingThatEndedDoesNotMatch() {
        #expect(GraphMeetingMatcher.match([event("a", start: "2026-12-08T08:00:00Z", end: "2026-12-08T09:00:00Z")], callStart: callStart, teamsTitle: nil) == nil)
    }

    @Test func anEventWithoutAnEndLastsAnHour() {
        #expect(GraphMeetingMatcher.match([event("a", start: "2026-12-08T08:30:00Z", end: nil)], callStart: callStart, teamsTitle: nil) != nil)
        #expect(GraphMeetingMatcher.match([event("a", start: "2026-12-08T08:27:00Z", end: nil)], callStart: callStart, teamsTitle: nil) == nil)
    }

    // MARK: Sign-in

    @Test func officeAsksForDefaultScopeAndTheOthersForNamedScopes() throws {
        let office = try #require(GraphAuthConfig(tenant: "organizations", clientID: "d3590ed6-52b3-4102-aeff-aad2292ab01c"))
        let tools = try #require(GraphAuthConfig(tenant: "organizations", clientID: "14d82eec-204b-4c2f-b7e8-296a70dab67e"))
        #expect(String(decoding: office.deviceCodeBody(), as: UTF8.self).contains("scope=https%3A%2F%2Fgraph.microsoft.com%2F.default%20offline_access"))
        #expect(String(decoding: office.refreshBody(refreshToken: "r"), as: UTF8.self).contains(".default"))
        #expect(String(decoding: tools.deviceCodeBody(), as: UTF8.self).contains("Calendars.Read"))
        #expect(!String(decoding: tools.deviceCodeBody(), as: UTF8.self).contains(".default"))
    }

    @Test func onlyMicrosoftAskingForSignInEndsTheSession() {
        for code in ["invalid_grant", "interaction_required", "invalid_client"] {
            #expect(GraphError(code: code, description: "").requiresSignIn)
        }
        for code in ["network", "temporarily_unavailable", "InvalidAuthenticationToken", "ErrorAccessDenied"] {
            #expect(!GraphError(code: code, description: "").requiresSignIn)
        }
    }
}
