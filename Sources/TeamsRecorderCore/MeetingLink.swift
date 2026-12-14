import Foundation

/// Links a recording to a calendar meeting afterwards, when that did not happen during the call.
public enum MeetingLink {
    /// Meetings that overlap the recording (from 15 minutes before its start), once each, by start time.
    /// Outlook comes first in `meetings`, so its version of a meeting wins over the macOS calendar.
    public static func candidates(_ meetings: [CalendarMeeting], for metadata: RecordingMetadata) -> [CalendarMeeting] {
        let from = metadata.startedAt.addingTimeInterval(-MeetingMatcher.earlyJoinMargin)
        let to = metadata.endedAt ?? metadata.startedAt.addingTimeInterval(60)
        var seen = Set<String>()
        return meetings
            .filter { $0.start < to && $0.end > from }
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.start < $1.start }
    }

    /// The meeting the app would have picked during the call, with a generic Teams title counting as none.
    public static func suggested(_ candidates: [CalendarMeeting], for metadata: RecordingMetadata) -> CalendarMeeting? {
        let title = metadata.callTitle.flatMap { TeamsWindowTitle.isGeneric($0) ? nil : $0 }
        return MeetingMatcher.match(candidates, callStart: metadata.startedAt, teamsTitle: title)
    }
}

extension RecordingMetadata {
    /// Takes the meeting's people, and its title unless you typed one yourself.
    public mutating func link(to meeting: CalendarMeeting) {
        if title == nil || title == callTitle || title.map(TeamsWindowTitle.isGeneric) == true { title = meeting.title }
        organizer = meeting.organizer
        invitees = meeting.invitees
        invitationText = meeting.notes
        isAdHoc = false
    }
}

/// Find and replace in a text, such as a misheard name in a summary.
public enum TextReplacement {
    /// The text with every match replaced, and how many there were. Case is ignored.
    /// With `wholeWords`, "Jon" does not match inside "Jonas".
    public static func replace(_ find: String, with replacement: String, in text: String, wholeWords: Bool) -> (text: String, count: Int) {
        guard let regex = regex(find, wholeWords: wholeWords) else { return (text, 0) }
        let range = NSRange(text.startIndex..., in: text)
        let count = regex.numberOfMatches(in: text, range: range)
        let template = NSRegularExpression.escapedTemplate(for: replacement)
        return (regex.stringByReplacingMatches(in: text, range: range, withTemplate: template), count)
    }

    public static func count(_ find: String, in text: String, wholeWords: Bool) -> Int {
        guard let regex = regex(find, wholeWords: wholeWords) else { return 0 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    private static func regex(_ find: String, wholeWords: Bool) -> NSRegularExpression? {
        let trimmed = find.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        let escaped = NSRegularExpression.escapedPattern(for: trimmed)
        // Word boundaries that also work next to letters with accents and hyphens.
        let pattern = wholeWords ? "(?<![\\p{L}\\p{N}])\(escaped)(?![\\p{L}\\p{N}])" : escaped
        return try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
    }
}
