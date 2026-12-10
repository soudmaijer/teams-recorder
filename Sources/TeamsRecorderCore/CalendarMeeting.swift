import Foundation

/// A calendar event, reduced to what a recording needs.
public struct CalendarMeeting: Equatable {
    public var title: String
    public var start: Date
    public var end: Date
    public var organizer: Participant?
    public var invitees: [Participant]
    public var isTeamsMeeting: Bool

    public init(
        title: String,
        start: Date,
        end: Date,
        organizer: Participant? = nil,
        invitees: [Participant] = [],
        isTeamsMeeting: Bool = false
    ) {
        self.title = title
        self.start = start
        self.end = end
        self.organizer = organizer
        self.invitees = invitees
        self.isTeamsMeeting = isTeamsMeeting
    }
}

/// Links a detected Teams call to a calendar meeting, for both Outlook and the macOS calendar.
public enum MeetingMatcher {
    /// People join up to this long before a meeting starts.
    public static let earlyJoinMargin: TimeInterval = 15 * 60
    /// Shorter texts only match exactly: "Syn" should not match "Syn met Jarno" by containment.
    static let minimumContainedLength = 4

    /// The meeting of a call that started at `callStart`, or nil when it is not clear which one.
    /// With a Teams title: exactly one running meeting whose subject matches it.
    /// Without one: exactly one running meeting, Teams meetings first.
    public static func match(_ meetings: [CalendarMeeting], callStart: Date, teamsTitle: String?) -> CalendarMeeting? {
        let running = meetings.filter { $0.start.addingTimeInterval(-earlyJoinMargin) <= callStart && callStart < $0.end }
        let matches: [CalendarMeeting]
        if let title = teamsTitle.map(normalized), !title.isEmpty {
            matches = running.filter { subjectMatches(normalized($0.title), title: title) }
        } else {
            let teams = running.filter(\.isTeamsMeeting)
            matches = teams.isEmpty ? running : teams
        }
        return matches.count == 1 ? matches[0] : nil
    }

    static func subjectMatches(_ subject: String, title: String) -> Bool {
        if subject == title { return true }
        guard subject.count >= minimumContainedLength, title.count >= minimumContainedLength else { return false }
        return subject.contains(title) || title.contains(subject)
    }

    /// Case and runs of whitespace ignored.
    static func normalized(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// macOS calendar events that can be a call: personal events (no Teams link and no invitees) never are,
    /// because an ad-hoc call often runs during one.
    public static func candidates(fromMacCalendar meetings: [CalendarMeeting]) -> [CalendarMeeting] {
        meetings.filter { $0.isTeamsMeeting || !$0.invitees.isEmpty }
    }
}

/// Decides, from what is known so far, which meeting a recorded call belongs to.
/// Outlook first, then the macOS calendar, both checked against the Teams title; otherwise an ad-hoc call.
public enum MeetingResolver {
    public enum Outcome: Equatable {
        /// Not enough is known yet: ask again on the next poll.
        case wait
        case meeting(CalendarMeeting, source: Source)
        case adHoc
    }

    public enum Source: String, Equatable { case outlook, macCalendar }

    /// How long to wait for the Teams title before matching without it.
    public static let titleWait: TimeInterval = 15
    /// How long to wait for Outlook before going on without it.
    public static let outlookWait: TimeInterval = 60

    /// - Parameter outlook: nil while Graph has not answered; empty when not signed in or nothing was found.
    public static func resolve(outlook: [CalendarMeeting]?, macCalendar: [CalendarMeeting], callStart: Date,
                               teamsTitle: String?, now: Date) -> Outcome {
        let waited = now.timeIntervalSince(callStart)
        if teamsTitle == nil && waited < titleWait { return .wait }
        if outlook == nil && waited < outlookWait { return .wait }
        if let meeting = MeetingMatcher.match(outlook ?? [], callStart: callStart, teamsTitle: teamsTitle) {
            return .meeting(meeting, source: .outlook)
        }
        let mac = MeetingMatcher.candidates(fromMacCalendar: macCalendar)
        if let meeting = MeetingMatcher.match(mac, callStart: callStart, teamsTitle: teamsTitle) {
            return .meeting(meeting, source: .macCalendar)
        }
        return .adHoc
    }
}
