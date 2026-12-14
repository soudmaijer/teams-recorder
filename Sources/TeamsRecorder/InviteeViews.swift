import AppKit
import SwiftUI
import TeamsRecorderCore

/// The organizer, then the invitees by role ("Verplicht", "Optioneel"), each with their answer to the invitation.
struct InviteeList: View {
    let organizer: Participant?
    let invitees: [Participant]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let organizer {
                ParticipantRow(participant: organizer, isOrganizer: true)
            }
            ForEach(InviteeGroups.grouped(invitees.filter { $0 != organizer }), id: \.role) { group in
                if let role = group.role {
                    Text(role.label).font(.caption.bold()).foregroundStyle(.secondary).padding(.top, 4)
                }
                ForEach(group.people, id: \.self) { person in
                    ParticipantRow(participant: person, isOrganizer: false)
                }
            }
        }
    }
}

/// The answer to an invitation as a small colored label.
struct ResponsePill: View {
    let response: Participant.Response

    var body: some View {
        Text(response.label)
            .font(.caption)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(color.opacity(0.18), in: Capsule())
            .foregroundStyle(color)
    }

    private var color: Color {
        switch response {
        case .accepted: .green
        case .tentative: .orange
        case .declined: .red
        case .noResponse: .secondary
        }
    }
}

/// The text of the invitation, selectable, with links you can click.
struct InvitationTextView: View {
    let text: String

    var body: some View {
        Text(Self.linked(text))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    static func linked(_ text: String) -> AttributedString {
        var attributed = AttributedString(text)
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return attributed }
        for match in detector.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let url = match.url, let range = Range(match.range, in: text),
                  let lower = AttributedString.Index(range.lowerBound, within: attributed),
                  let upper = AttributedString.Index(range.upperBound, within: attributed) else { continue }
            attributed[lower..<upper].link = url
        }
        return attributed
    }
}
