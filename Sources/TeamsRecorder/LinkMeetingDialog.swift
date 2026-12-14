import SwiftUI
import TeamsRecorderCore

/// What a meeting does when you link it to a calendar meeting afterwards.
struct MeetingLinking {
    let candidates: () async -> [CalendarMeeting]
    let link: (CalendarMeeting) -> Void
}

/// "Koppel aan agenda": pick the calendar meeting of a recording that was not linked during the call.
struct LinkMeetingDialog: View {
    let metadata: RecordingMetadata
    let linking: MeetingLinking
    @StateObject private var state = LinkMeetingState()

    var body: some View {
        StartDialog(title: String(localized: "Koppel aan agenda"), startTitle: String(localized: "Koppelen"),
                    canStart: selected != nil, onStart: { if let selected { linking.link(selected) } }) {
            if let candidates = state.candidates {
                if candidates.isEmpty {
                    Text("Geen afspraken gevonden rond deze opname, in Outlook of de agenda van je Mac.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    // One row per meeting, under each other: a radio group in a form lays them side by side.
                    ForEach(candidates, id: \.id) { meeting in
                        Button {
                            state.selectedID = meeting.id
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: meeting.id == state.selectedID ? "largecircle.fill.circle" : "circle")
                                    .foregroundStyle(meeting.id == state.selectedID ? Color.accentColor : Color.secondary)
                                Text(label(for: meeting))
                                Spacer()
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Text("De opname krijgt de titel en deelnemers van de afspraak. Een titel die je zelf typte, blijft.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Afspraken zoeken…").foregroundStyle(.secondary)
                }
            }
        }
        .task {
            let found = await linking.candidates()
            state.candidates = found
            state.selectedID = (MeetingLink.suggested(found, for: metadata) ?? found.first)?.id
        }
    }

    private var selected: CalendarMeeting? {
        state.candidates?.first { $0.id == state.selectedID }
    }

    private func label(for meeting: CalendarMeeting) -> String {
        let start = meeting.start.formatted(date: .omitted, time: .shortened)
        let end = meeting.end.formatted(date: .omitted, time: .shortened)
        return "\(meeting.title) · \(start) – \(end)"
    }
}

/// Find and replace in a summary, such as a misheard name.
struct ReplaceDialog: View {
    let text: String
    let onReplace: (_ find: String, _ replacement: String, _ wholeWords: Bool) -> Void
    @StateObject private var state = ReplaceState()

    var body: some View {
        let count = TextReplacement.count(state.find, in: text, wholeWords: state.wholeWords)
        StartDialog(title: String(localized: "Zoek en vervang"), startTitle: String(localized: "Vervang alles"),
                    canStart: count > 0, onStart: { onReplace(state.find, state.replacement, state.wholeWords) }) {
            InputField(label: "Zoek", text: $state.find, prompt: Text("Bijvoorbeeld: Jon"))
            InputField(label: "Vervang door", text: $state.replacement, prompt: Text("Bijvoorbeeld: John Doe"))
            Toggle("Alleen hele woorden", isOn: $state.wholeWords)
            Text(state.find.trimmingCharacters(in: .whitespaces).isEmpty ? String(localized: "Hoofdletters maken niet uit.") : String(localized: "\(count) keer gevonden."))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

final class LinkMeetingState: ObservableObject {
    @Published var candidates: [CalendarMeeting]?
    @Published var selectedID: String?
}

final class ReplaceState: ObservableObject {
    @Published var find = ""
    @Published var replacement = ""
    @Published var wholeWords = true
}

/// Whether a sheet of a view is open.
final class SheetFlag: ObservableObject {
    @Published var isShown = false
}
