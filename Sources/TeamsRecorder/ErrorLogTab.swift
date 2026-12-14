import SwiftUI
import TeamsRecorderCore

/// Settings tab "Foutlog": the newest errors, with the detail of the selected one.
struct ErrorLogTab: View {
    @ObservedObject var log: ErrorLog
    @StateObject private var selection = ErrorLogSelection()
    @StateObject private var feedback = CopyFeedback()

    var body: some View {
        Form {
            Section("Fouten") {
                if log.entries.isEmpty {
                    Text("Er zijn geen fouten gelogd. Gaat er iets mis bij opnemen, transcriberen of samenvatten, dan staat het hier.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(log.entries) { entry in
                        row(entry)
                    }
                }
            }
            if let entry = log.entries.first(where: { $0.id == selection.id }), !entry.detail.isEmpty {
                Section("Details") {
                    Text(entry.detail)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Acties") {
                HStack {
                    Button(feedback.copied ? "Gekopieerd" : "Kopieer alles") { feedback.copy(allText) }
                    Button("Wis", role: .destructive) { log.clear() }
                }
                .disabled(log.entries.isEmpty)
                Text("De log bewaart de laatste 200 fouten, zonder meetingtitels, namen, transcripttekst of sleutels.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func row(_ entry: ErrorLogEntry) -> some View {
        Button {
            selection.id = selection.id == entry.id ? nil : entry.id
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(entry.date, format: .dateTime.day().month().hour().minute())
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(width: 90, alignment: .leading)
                Text(entry.area.label)
                    .font(.caption)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(.quaternary))
                    .frame(width: 110, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title)
                    if let fix = entry.fix {
                        Text(fix).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowBackground(selection.id == entry.id ? Color.accentColor.opacity(0.15) : nil)
    }

    private var allText: String {
        log.entries.map { $0.copyText(dateText: $0.date.formatted(date: .numeric, time: .standard)) }.joined(separator: "\n\n")
    }
}

final class ErrorLogSelection: ObservableObject {
    @Published var id: UUID?
}
