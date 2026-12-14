import Foundation

/// A calendar event, reduced to what a recording needs.
public struct CalendarMeeting: Equatable {
    public var title: String
    public var start: Date
    public var end: Date
    public var organizer: Participant?
    public var invitees: [Participant]
    public var isTeamsMeeting: Bool
    /// The link that opens the meeting in Teams, when the event has one.
    public var joinURL: URL?
    /// The text of the invitation, cleaned by `InvitationText`.
    public var notes: String?

    /// Stable within a day: the same meeting from Outlook and from the macOS calendar gets the same ID.
    public var id: String { "meeting:\(MeetingMatcher.normalized(title))@\(Int(start.timeIntervalSince1970 / 60))" }

    public init(
        title: String,
        start: Date,
        end: Date,
        organizer: Participant? = nil,
        invitees: [Participant] = [],
        isTeamsMeeting: Bool = false,
        joinURL: URL? = nil,
        notes: String? = nil
    ) {
        self.notes = notes
        self.title = title
        self.start = start
        self.end = end
        self.organizer = organizer
        self.invitees = invitees
        self.isTeamsMeeting = isTeamsMeeting
        self.joinURL = joinURL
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

/// The Teams link in the text of a calendar event (location, notes or URL).
public enum TeamsLink {
    public static func find(in text: String) -> URL? {
        guard let range = text.range(of: #"https://teams\.microsoft\.com/[^\s<>"'\)\]]+"#, options: .regularExpression) else { return nil }
        return URL(string: String(text[range]))
    }
}

/// The meetings of today that are still to come or running, for the list on the left.
public enum UpcomingMeetings {
    /// Outlook first, then the macOS calendar; the same meeting in both counts once, the Outlook one wins.
    /// Both lists must already be candidates: no cancelled, declined, all-day or personal events.
    public static func today(outlook: [CalendarMeeting], macCalendar: [CalendarMeeting], now: Date,
                             calendar: Calendar = .current) -> [CalendarMeeting] {
        var seen = Set<String>()
        return (outlook + macCalendar)
            .filter { $0.end > now && calendar.isDate($0.start, inSameDayAs: now) || ($0.start <= now && now < $0.end) }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.start < $1.start }
    }

    /// Leaves out meetings that are already recorded or being recorded: they are under Vandaag.
    /// A recording belongs to a meeting with the same title that it started in, or up to 15 minutes before.
    public static func notRecorded(_ meetings: [CalendarMeeting], recordings: [Recording]) -> [CalendarMeeting] {
        meetings.filter { meeting in
            let title = MeetingMatcher.normalized(meeting.title)
            return !recordings.contains { recording in
                let started = recording.metadata.startedAt
                let titles = [recording.metadata.title, recording.metadata.callTitle].compactMap { $0 }.map(MeetingMatcher.normalized)
                return titles.contains(title) && started >= meeting.start.addingTimeInterval(-15 * 60) && started < meeting.end
            }
        }
    }
}
