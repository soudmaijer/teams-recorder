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

public enum MeetingMatcher {
    /// People often join a few minutes early, so a meeting counts from this long before its start.
    public static let earlyJoinMargin: TimeInterval = 10 * 60

    /// The meeting a recording that started at `recordingStart` most likely belongs to:
    /// a meeting running at that moment, Teams meetings first, then the one whose start is closest.
    /// Personal events (no Teams link and no invitees) never match: an ad-hoc call often runs during one.
    public static func bestMatch(for recordingStart: Date, in meetings: [CalendarMeeting]) -> CalendarMeeting? {
        meetings
            .filter { $0.isTeamsMeeting || !$0.invitees.isEmpty }
            .filter { $0.start.addingTimeInterval(-earlyJoinMargin) <= recordingStart && recordingStart < $0.end }
            .min { lhs, rhs in
                if lhs.isTeamsMeeting != rhs.isTeamsMeeting { return lhs.isTeamsMeeting }
                return abs(lhs.start.timeIntervalSince(recordingStart)) < abs(rhs.start.timeIntervalSince(recordingStart))
            }
    }
}
