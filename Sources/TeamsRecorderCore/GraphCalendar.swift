import Foundation

/// A person on a Graph event.
public struct GraphAttendee: Equatable, Sendable {
    public enum Kind: String, Sendable { case required, optional, resource }

    public let name: String
    public let email: String?
    public let kind: Kind
    public let response: Participant.Response?

    public init(name: String, email: String?, kind: Kind, response: Participant.Response? = nil) {
        self.name = name
        self.email = email
        self.kind = kind
        self.response = response
    }

    /// Graph's status.response: accepted, tentativelyAccepted, declined, none, notResponded, organizer.
    public static func response(_ value: String?) -> Participant.Response? {
        switch value {
        case "accepted", "organizer": .accepted
        case "tentativelyAccepted": .tentative
        case "declined": .declined
        case "none", "notResponded": Participant.Response.noResponse
        default: nil
        }
    }

    var participant: Participant {
        Participant(name: name, email: email, role: kind == .optional ? .optional : .required, response: response)
    }
}

/// A calendar event from Graph's calendarView, with times in UTC.
public struct GraphEvent: Equatable, Sendable {
    public let subject: String
    public let start: Date?
    public let end: Date?
    public let isOnlineMeeting: Bool
    public let isAllDay: Bool
    public let isCancelled: Bool
    /// The user said no to this meeting.
    public let isDeclined: Bool
    public let organizer: GraphAttendee?
    public let attendees: [GraphAttendee]
    public var joinURL: URL?
    /// The invitation text, as plain text (asked for with `GraphCalendar.preferHeader`).
    public var body: String?

    public init(subject: String, start: Date?, end: Date? = nil, isOnlineMeeting: Bool = false, isAllDay: Bool = false,
                isCancelled: Bool = false, isDeclined: Bool = false, organizer: GraphAttendee? = nil, attendees: [GraphAttendee] = [],
                joinURL: URL? = nil, body: String? = nil) {
        self.body = body
        self.joinURL = joinURL
        self.subject = subject
        self.start = start
        self.end = end
        self.isOnlineMeeting = isOnlineMeeting
        self.isAllDay = isAllDay
        self.isCancelled = isCancelled
        self.isDeclined = isDeclined
        self.organizer = organizer
        self.attendees = attendees
    }

    public var attendeeCount: Int { attendees.count }

    /// The people in the meeting: the organizer first, then the attendees, without rooms and without duplicates.
    /// Graph leaves the organizer out of `attendees` on the organizer's own copy, and in it on the others' copies.
    public var people: [GraphAttendee] {
        var seen = Set<String>()
        return ([organizer].compactMap { $0 } + attendees)
            .filter { $0.kind != .resource }
            .filter { seen.insert(($0.email ?? $0.name).lowercased()).inserted }
    }

    public static func parseList(_ data: Data) throws -> [GraphEvent] {
        try parsePage(data).events
    }

    /// One page of a calendarView response, and the link to the next page.
    public static func parsePage(_ data: Data) throws -> (events: [GraphEvent], nextLink: URL?) {
        let json = try GraphResponse.object(data)
        guard let values = json["value"] as? [[String: Any]] else {
            throw GraphError(code: "invalid_response", description: "no value array")
        }
        let next = (json["@odata.nextLink"] as? String).flatMap(URL.init(string:))
        return (values.map(event), next)
    }

    private static func event(_ json: [String: Any]) -> GraphEvent {
        let response = (json["responseStatus"] as? [String: Any])?["response"] as? String
        return GraphEvent(
            subject: (json["subject"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
            start: time(json["start"]),
            end: time(json["end"]),
            isOnlineMeeting: json["isOnlineMeeting"] as? Bool ?? false,
            isAllDay: json["isAllDay"] as? Bool ?? false,
            isCancelled: json["isCancelled"] as? Bool ?? false,
            isDeclined: response == "declined",
            organizer: person(json["organizer"], kind: .required, response: .accepted),
            attendees: (json["attendees"] as? [[String: Any]] ?? []).compactMap { attendee in
                person(attendee, kind: GraphAttendee.Kind(rawValue: attendee["type"] as? String ?? "") ?? .required,
                       response: GraphAttendee.response((attendee["status"] as? [String: Any])?["response"] as? String))
            },
            joinURL: ((json["onlineMeeting"] as? [String: Any])?["joinUrl"] as? String).flatMap(URL.init(string:)),
            body: (json["body"] as? [String: Any])?["content"] as? String
        )
    }

    private static func time(_ value: Any?) -> Date? {
        ((value as? [String: Any])?["dateTime"] as? String).flatMap(GraphResponse.date)
    }

    private static func person(_ value: Any?, kind: GraphAttendee.Kind, response: Participant.Response? = nil) -> GraphAttendee? {
        guard let address = (value as? [String: Any])?["emailAddress"] as? [String: Any] else { return nil }
        let email = (address["address"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let name = (address["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? email
        guard let name else { return nil }
        return GraphAttendee(name: name, email: email, kind: kind, response: response)
    }
}

public enum GraphCalendar {
    /// A safety stop for `@odata.nextLink`: a busy calendar never needs more for one window.
    public static let pageLimit = 10

    /// Graph returns all times in UTC with this header, so no Windows time zone names need parsing.
    /// The invitation text comes as plain text instead of HTML.
    public static let preferHeader = (field: "Prefer", value: #"outlook.timezone="UTC", outlook.body-content-type="text""#)

    /// calendarView expands recurring meetings into their occurrences, unlike /me/events.
    public static func calendarViewURL(from start: Date, to end: Date) -> URL {
        let format = ISO8601DateFormatter()
        var components = URLComponents(string: "https://graph.microsoft.com/v1.0/me/calendarView")!
        components.queryItems = [
            URLQueryItem(name: "startDateTime", value: format.string(from: start)),
            URLQueryItem(name: "endDateTime", value: format.string(from: end)),
            URLQueryItem(name: "$select", value: "subject,start,end,isAllDay,isCancelled,isOnlineMeeting,onlineMeeting,responseStatus,organizer,attendees,body"),
            URLQueryItem(name: "$orderby", value: "start/dateTime"),
            URLQueryItem(name: "$top", value: "50"),
        ]
        return components.url!
    }

    /// The events of the local calendar day around `date`.
    public static func calendarViewURL(day date: Date, calendar: Calendar = .current) -> URL {
        let start = calendar.startOfDay(for: date)
        return calendarViewURL(from: start, to: calendar.date(byAdding: .day, value: 1, to: start)!)
    }

    /// The events around the start of a call: those running then, and those starting in the early-join margin.
    public static func calendarViewURL(aroundCallStart start: Date) -> URL {
        calendarViewURL(from: start, to: start.addingTimeInterval(MeetingMatcher.earlyJoinMargin + 60))
    }

    /// All events of a window: follows `@odata.nextLink` up to `pageLimit` pages.
    public static func fetchAll(_ first: URL, get: (URL) async throws -> Data) async throws -> [GraphEvent] {
        var events: [GraphEvent] = []
        var next: URL? = first
        var pages = 0
        while let url = next, pages < pageLimit {
            let page = try GraphEvent.parsePage(try await get(url))
            events += page.events
            next = page.nextLink
            pages += 1
        }
        return events
    }
}

/// Turns Outlook events into the meetings a call can belong to.
public enum GraphMeetingMatcher {
    /// An event without an end counts as this long.
    public static let defaultLength: TimeInterval = 60 * 60

    /// Events that can be a call: not cancelled, declined or all-day, and with at least two people besides rooms.
    public static func meetings(from events: [GraphEvent]) -> [CalendarMeeting] {
        events.compactMap { event in
            guard let start = event.start, !event.isCancelled, !event.isDeclined, !event.isAllDay, event.people.count >= 2
            else { return nil }
            let organizer = event.organizer.map { Participant(name: $0.name, email: $0.email, response: .accepted) }
            return CalendarMeeting(
                title: event.subject,
                start: start,
                end: event.end ?? start.addingTimeInterval(defaultLength),
                organizer: organizer,
                invitees: event.people.map(\.participant).filter { $0 != organizer },
                isTeamsMeeting: event.isOnlineMeeting,
                joinURL: event.joinURL,
                notes: InvitationText.cleaned(event.body)
            )
        }
    }

    /// The Outlook meeting of a call, by the rules of `MeetingMatcher`.
    public static func match(_ events: [GraphEvent], callStart: Date, teamsTitle: String?) -> CalendarMeeting? {
        MeetingMatcher.match(meetings(from: events), callStart: callStart, teamsTitle: teamsTitle)
    }
}
