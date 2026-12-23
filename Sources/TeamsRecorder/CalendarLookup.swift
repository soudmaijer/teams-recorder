import EventKit
import Foundation
import TeamsRecorderCore

/// Reads meetings from the macOS calendar (including Exchange accounts added in Internet Accounts).
final class CalendarLookup {
    private let store = EKEventStore()

    func requestAccess() async -> Bool {
        (try? await store.requestFullAccessToEvents()) ?? false
    }

    func meetings(around date: Date) -> [CalendarMeeting] {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return [] }
        let predicate = store.predicateForEvents(
            withStart: date.addingTimeInterval(-12 * 3600), end: date.addingTimeInterval(12 * 3600), calendars: nil
        )
        return store.events(matching: predicate)
            .filter { !$0.isAllDay && $0.status != .canceled && !Self.isDeclined($0) }
            .map(Self.meeting)
    }

    private static func isDeclined(_ event: EKEvent) -> Bool {
        (event.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined }
    }

    private static func meeting(from event: EKEvent) -> CalendarMeeting {
        let text = [event.location, event.notes, event.url?.absoluteString].compactMap { $0 }.joined(separator: " ")
        return CalendarMeeting(
            title: event.title ?? "",
            start: event.startDate,
            end: event.endDate,
            organizer: event.organizer.map(participant),
            invitees: (event.attendees ?? []).filter { $0.participantType != .room }.map(participant),
            isTeamsMeeting: text.localizedCaseInsensitiveContains("teams.microsoft.com"),
            joinURL: TeamsLink.find(in: text),
            notes: InvitationText.cleaned(event.notes)
        )
    }

    private static func participant(from attendee: EKParticipant) -> Participant {
        let address = attendee.url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
        let email = address.contains("@") ? address : nil
        return Participant(name: attendee.name ?? email ?? String(localized: "Onbekend"), email: email,
                           role: attendee.participantRole == .optional ? .optional : .required,
                           response: response(attendee.participantStatus))
    }

    private static func response(_ status: EKParticipantStatus) -> Participant.Response? {
        switch status {
        case .accepted, .completed: .accepted
        case .tentative: .tentative
        case .declined: .declined
        case .pending: Participant.Response.noResponse
        default: nil
        }
    }
}
