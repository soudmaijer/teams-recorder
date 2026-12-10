import Foundation
import Testing
@testable import TeamsRecorderCore

struct UpcomingMeetingsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }
    private let now = ISO8601DateFormatter().date(from: "2026-12-10T10:00:00Z")!   // 11:00 in Amsterdam

    private func meeting(_ title: String, startMinutes: Double, minutes: Double = 30, joinURL: URL? = nil, invitees: [Participant] = []) -> CalendarMeeting {
        let start = now.addingTimeInterval(startMinutes * 60)
        return CalendarMeeting(title: title, start: start, end: start.addingTimeInterval(minutes * 60), invitees: invitees, isTeamsMeeting: true, joinURL: joinURL)
    }

    @Test func keepsRunningAndLaterMeetingsOfToday() {
        let ended = meeting("Ended", startMinutes: -60)
        let running = meeting("Running", startMinutes: -10)
        let later = meeting("Later", startMinutes: 120)
        let tomorrow = meeting("Tomorrow", startMinutes: 24 * 60)
        let result = UpcomingMeetings.today(outlook: [], macCalendar: [later, tomorrow, ended, running], now: now, calendar: calendar)
        #expect(result.map(\.title) == ["Running", "Later"])
    }

    @Test func theSameMeetingCountsOnceAndOutlookWins() {
        let outlook = meeting("Sprint review", startMinutes: 60, invitees: [Participant(name: "Jarno")])
        let mac = meeting("sprint  REVIEW", startMinutes: 60)
        let result = UpcomingMeetings.today(outlook: [outlook], macCalendar: [mac], now: now, calendar: calendar)
        #expect(result == [outlook])
    }

    @Test func meetingsWithTheSameTitleAtOtherTimesStay() {
        let result = UpcomingMeetings.today(outlook: [meeting("Sync", startMinutes: 60)], macCalendar: [meeting("Sync", startMinutes: 180)], now: now, calendar: calendar)
        #expect(result.count == 2)
    }

    @Test func findsTheTeamsLinkInEventText() {
        let notes = "Microsoft Teams-vergadering\nDeelnemen: https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=x <https://aka.ms/x>"
        #expect(TeamsLink.find(in: notes)?.absoluteString == "https://teams.microsoft.com/l/meetup-join/19%3ameeting_abc%40thread.v2/0?context=x")
        #expect(TeamsLink.find(in: "Zaal 4") == nil)
    }

    @Test func readsTheJoinURLFromGraph() throws {
        let body = #"{"value":[{"subject":"a","onlineMeeting":{"joinUrl":"https://teams.microsoft.com/l/meetup-join/xyz"}}]}"#
        #expect(try GraphEvent.parseList(Data(body.utf8)).first?.joinURL?.absoluteString == "https://teams.microsoft.com/l/meetup-join/xyz")
    }

    private func recording(_ title: String?, startedMinutes: Double, callTitle: String? = nil) -> Recording {
        var metadata = RecordingMetadata(startedAt: now.addingTimeInterval(startedMinutes * 60), title: title)
        metadata.callTitle = callTitle
        return Recording(folder: URL(fileURLWithPath: "/tmp/r"), metadata: metadata)
    }

    @Test func leavesOutAMeetingThatIsBeingRecorded() {
        let running = meeting("TA Foundation Legacy", startMinutes: -30, minutes: 60)
        let later = meeting("Pilot voorbereiding", startMinutes: 30)
        let shown = UpcomingMeetings.notRecorded([running, later], recordings: [recording("TA Foundation legacy", startedMinutes: -28)])
        #expect(shown.map(\.title) == ["Pilot voorbereiding"])
    }

    @Test func matchesTheTeamsTitleAndAnEarlyStart() {
        let soon = meeting("Sprint planning", startMinutes: 10)
        #expect(UpcomingMeetings.notRecorded([soon], recordings: [recording(nil, startedMinutes: 0, callTitle: "Sprint planning")]).isEmpty)
    }

    @Test func keepsAMeetingWhenTheRecordingIsOfAnotherTime() {
        let afternoon = meeting("Standup", startMinutes: 120)
        #expect(UpcomingMeetings.notRecorded([afternoon], recordings: [recording("Standup", startedMinutes: -60)]).count == 1)
        #expect(UpcomingMeetings.notRecorded([afternoon], recordings: [recording("Review", startedMinutes: 120)]).count == 1)
    }
}
