import SwiftUI
import TeamsRecorderCore

/// Shows the version, the update status and a button to check or install.
struct UpdateRow: View {
    @ObservedObject var updater: Updater
    @StateObject private var notesSheet = SheetFlag()

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Versie \(updater.currentVersion)")
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(isFailure ? .red : .secondary)
            }
            Spacer()
            if updater.available?.notes.isEmpty == false || !updater.notesOfLastUpdate.isEmpty {
                Button(updater.available == nil ? String(localized: "Wat is er nieuw") : String(localized: "Wat brengt de update")) {
                    notesSheet.isShown = true
                }
                .sheet(isPresented: $notesSheet.isShown) {
                    ReleaseNotesSheet(entries: updater.available?.notes ?? updater.notesOfLastUpdate)
                }
            }
            if updater.isInstalling {
                ProgressView().controlSize(.small)
            } else if let update = updater.available {
                Button("Installeer \(update.version.description)") { Task { await updater.install() } }
            } else {
                Button("Nu controleren") { Task { await UpdateDialog.checkAndAsk(updater) } }
                    .disabled(updater.status == .checking)
            }
        }
    }

    private var isFailure: Bool {
        if case .failed = updater.status { return true }
        return false
    }

    private var lastCheckedText: String {
        guard let date = updater.lastChecked else { return String(localized: "Nog niet gecontroleerd") }
        return String(localized: "Laatste controle: \(date.formatted(date: .abbreviated, time: .shortened))")
    }

    private var statusText: String {
        switch updater.status {
        case .idle, .upToDate: updater.available.map { String(localized: "Versie \($0.version.description) is beschikbaar") } ?? lastCheckedText
        case .checking: String(localized: "Controleren…")
        case .downloading(let version): String(localized: "Versie \(version) downloaden…")
        case .waitingForCallToEnd(let version): String(localized: "Versie \(version) wordt geïnstalleerd na de call")
        case .failed(let error): [error.title, error.fix].compactMap { $0 }.joined(separator: "\n")
        }
    }
}

/// The changelog entries of an update, newest first.
struct ReleaseNotesSheet: View {
    let entries: [Changelog.Entry]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Wat is er nieuw").font(.headline)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(entries, id: \.version.description) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text("Versie \(entry.version.description)").font(.subheadline.bold())
                                if let date = entry.date { Text(date).font(.caption).foregroundStyle(.secondary) }
                            }
                            ForEach(entry.items, id: \.self) { item in
                                // Items can hold Markdown such as `code`.
                                Text((try? AttributedString(markdown: "• " + item)) ?? AttributedString("• " + item))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            }
            .frame(height: 320)
            HStack {
                Link("Alle wijzigingen", destination: Changelog.pageURL)
                Spacer()
                Button("Sluiten") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}
