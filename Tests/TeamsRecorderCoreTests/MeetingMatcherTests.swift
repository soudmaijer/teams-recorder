import Foundation
import Testing
@testable import TeamsRecorderCore

struct MeetingMatcherTests {
    let nine = Date(timeIntervalSince1970: 1_700_000_000)

    func meeting(
        _ title: String, startOffset: TimeInterval = 0, minutes: Double = 30, teams: Bool = true, invitees: [Participant] = []
    ) -> CalendarMeeting {
        CalendarMeeting(
            title: title, start: nine + startOffset, end: nine + startOffset + minutes * 60,
            invitees: invitees, isTeamsMeeting: teams
        )
    }

    // MARK: Matcher

    @Test func matchesTheMeetingRunningAtCallStart() {
        let standup = meeting("Standup")
        #expect(MeetingMatcher.match([standup], callStart: nine + 120, teamsTitle: nil) == standup)
    }

    @Test func matchesWhenJoiningUpToFifteenMinutesEarly() {
        let standup = meeting("Standup")
        #expect(MeetingMatcher.match([standup], callStart: nine - 15 * 60, teamsTitle: nil) == standup)
        #expect(MeetingMatcher.match([standup], callStart: nine - 16 * 60, teamsTitle: nil) == nil)
    }

    @Test func ignoresMeetingsOutsideCallStart() {
        let later = meeting("Later", startOffset: 3600)
        let ended = meeting("Ended", startOffset: -3600)
        #expect(MeetingMatcher.match([later, ended], callStart: nine, teamsTitle: nil) == nil)
    }

    @Test func withoutTitlePrefersTheOnlyTeamsMeeting() {
        let blocker = meeting("Focus time", minutes: 60, teams: false, invitees: [Participant(name: "Jan")])
        let call = meeting("Klantoverleg", startOffset: -15 * 60, minutes: 60)
        #expect(MeetingMatcher.match([blocker, call], callStart: nine, teamsTitle: nil) == call)
    }

    @Test func withoutTitleTwoTeamsMeetingsAreUnclear() {
        let workshop = meeting("Workshop", startOffset: -2 * 3600, minutes: 240)
        let sync = meeting("Sync", startOffset: 60)
        #expect(MeetingMatcher.match([workshop, sync], callStart: nine, teamsTitle: nil) == nil)
    }

    @Test func theTeamsTitlePicksTheMeeting() {
        let workshop = meeting("Workshop", startOffset: -2 * 3600, minutes: 240)
        let sync = meeting("Sync met Jarno", startOffset: 60)
        #expect(MeetingMatcher.match([workshop, sync], callStart: nine, teamsTitle: "sync met  jarno") == sync)
    }

    @Test func aTeamsTitleThatMatchesNothingGivesNoMeeting() {
        #expect(MeetingMatcher.match([meeting("Standup")], callStart: nine, teamsTitle: "Sanne de Boer") == nil)
    }

    @Test func macCalendarSkipsPersonalEvents() {
        let todo = meeting("To do: gordijnen uitkloppen", startOffset: -3600, minutes: 480, teams: false)
        let overleg = meeting("Overleg", teams: false, invitees: [Participant(name: "Jan")])
        #expect(MeetingMatcher.candidates(fromMacCalendar: [todo, overleg]) == [overleg])
    }

    // MARK: Resolver

    private func resolve(outlook: [CalendarMeeting]?, mac: [CalendarMeeting] = [], title: String?, after seconds: TimeInterval)
        -> MeetingResolver.Outcome {
        MeetingResolver.resolve(outlook: outlook, macCalendar: mac, callStart: nine, teamsTitle: title, now: nine + seconds)
    }

    @Test func waitsForTheTeamsTitleForFifteenSeconds() {
        #expect(resolve(outlook: [], mac: [meeting("Standup")], title: nil, after: 5) == .wait)
        #expect(resolve(outlook: [], mac: [meeting("Standup")], title: nil, after: 15) == .meeting(meeting("Standup"), source: .macCalendar))
    }

    @Test func waitsForOutlookForAMinute() {
        #expect(resolve(outlook: nil, mac: [meeting("Standup")], title: "Standup", after: 30) == .wait)
        #expect(resolve(outlook: nil, mac: [meeting("Standup")], title: "Standup", after: 60) == .meeting(meeting("Standup"), source: .macCalendar))
    }

    @Test func outlookComesBeforeTheMacCalendar() {
        let outlook = meeting("Standup", invitees: [Participant(name: "Jarno")])
        #expect(resolve(outlook: [outlook], mac: [meeting("Standup")], title: "Standup", after: 2) == .meeting(outlook, source: .outlook))
    }

    @Test func theMacCalendarMustAlsoMatchTheTeamsTitle() {
        #expect(resolve(outlook: [], mac: [meeting("Standup")], title: "My meeting blabla", after: 2) == .adHoc)
    }

    @Test func nothingMatchingIsAnAdHocCall() {
        #expect(resolve(outlook: [], title: "My meeting blabla", after: 2) == .adHoc)
        #expect(resolve(outlook: [], title: nil, after: 15) == .adHoc)
    }
}
