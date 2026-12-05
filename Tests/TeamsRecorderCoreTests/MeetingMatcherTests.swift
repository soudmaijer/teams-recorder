import Foundation
import Testing
@testable import TeamsRecorderCore

struct MeetingMatcherTests {
    let nine = Date(timeIntervalSince1970: 1_700_000_000)

    func meeting(
        _ title: String, startOffset: TimeInterval, minutes: Double, teams: Bool = true, invitees: [Participant] = []
    ) -> CalendarMeeting {
        CalendarMeeting(
            title: title, start: nine + startOffset, end: nine + startOffset + minutes * 60,
            invitees: invitees, isTeamsMeeting: teams
        )
    }

    @Test func matchesMeetingRunningAtRecordingStart() {
        let standup = meeting("Standup", startOffset: 0, minutes: 30)
        #expect(MeetingMatcher.bestMatch(for: nine + 120, in: [standup]) == standup)
    }

    @Test func matchesWhenJoiningEarly() {
        let standup = meeting("Standup", startOffset: 0, minutes: 30)
        #expect(MeetingMatcher.bestMatch(for: nine - 5 * 60, in: [standup]) == standup)
    }

    @Test func ignoresMeetingsOutsideRecordingStart() {
        let later = meeting("Later", startOffset: 3600, minutes: 30)
        let ended = meeting("Ended", startOffset: -3600, minutes: 30)
        #expect(MeetingMatcher.bestMatch(for: nine, in: [later, ended]) == nil)
    }

    @Test func prefersTeamsMeeting() {
        let blocker = meeting("Focus time", startOffset: 0, minutes: 60, teams: false, invitees: [Participant(name: "Jan")])
        let call = meeting("Klantoverleg", startOffset: -15 * 60, minutes: 60, teams: true)
        #expect(MeetingMatcher.bestMatch(for: nine, in: [blocker, call]) == call)
    }

    @Test func prefersClosestStart() {
        let allDay = meeting("Workshop", startOffset: -2 * 3600, minutes: 240, teams: true)
        let sync = meeting("Sync", startOffset: 60, minutes: 30, teams: true)
        #expect(MeetingMatcher.bestMatch(for: nine, in: [allDay, sync]) == sync)
    }

    @Test func ignoresPersonalEventWithoutTeamsLinkOrInvitees() {
        let todo = meeting("To do: gordijnen uitkloppen", startOffset: -3600, minutes: 480, teams: false)
        #expect(MeetingMatcher.bestMatch(for: nine, in: [todo]) == nil)
    }

    @Test func matchesNonTeamsMeetingWithInvitees() {
        let meetingWithInvitees = meeting("Overleg", startOffset: 0, minutes: 30, teams: false, invitees: [Participant(name: "Jan")])
        #expect(MeetingMatcher.bestMatch(for: nine, in: [meetingWithInvitees]) == meetingWithInvitees)
    }
}
