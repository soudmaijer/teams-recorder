import SwiftUI

/// Shows the version, the update status and a button to check or install.
struct UpdateRow: View {
    @ObservedObject var updater: Updater

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Versie \(updater.currentVersion)")
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(isFailure ? .red : .secondary)
            }
            Spacer()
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
        case .failed(let message): message
        }
    }
}
