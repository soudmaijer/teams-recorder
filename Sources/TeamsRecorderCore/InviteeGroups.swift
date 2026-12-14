import Foundation

/// Invitees by role, for the list under a meeting: required first, then optional.
public enum InviteeGroups {
    public struct Group: Equatable {
        /// Nil when everyone is required: then the list needs no headings.
        public let role: Participant.Role?
        public let people: [Participant]
    }

    /// People without a role (older recordings) count as required.
    public static func grouped(_ invitees: [Participant]) -> [Group] {
        let optional = invitees.filter { $0.role == .optional }
        let required = invitees.filter { $0.role != .optional }
        if optional.isEmpty { return required.isEmpty ? [] : [Group(role: nil, people: required)] }
        return [Group(role: .required, people: required), Group(role: .optional, people: optional)].filter { !$0.people.isEmpty }
    }

    /// "Sanne de Boer (optioneel, afgewezen)" for a prompt.
    public static func promptName(_ person: Participant) -> String {
        var notes: [String] = []
        if person.role == .optional { notes.append(String(localized: "optioneel")) }
        if person.response == .declined { notes.append(String(localized: "afgewezen")) }
        return notes.isEmpty ? person.name : "\(person.name) (\(notes.joined(separator: ", ")))"
    }
}

extension Participant.Response {
    public var label: String {
        switch self {
        case .accepted: String(localized: "Geaccepteerd")
        case .tentative: String(localized: "Voorlopig")
        case .declined: String(localized: "Afgewezen")
        case .noResponse: String(localized: "Geen reactie")
        }
    }
}

extension Participant.Role {
    public var label: String {
        switch self {
        case .required: String(localized: "Verplicht")
        case .optional: String(localized: "Optioneel")
        }
    }
}
