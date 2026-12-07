import AppKit
import SwiftUI

struct MenuContent: View {
    @ObservedObject var controller: RecordingController
    @ObservedObject var updater: Updater
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if let recording = controller.activeRecording {
            Text("Opname loopt sinds \(recording.metadata.startedAt.formatted(date: .omitted, time: .shortened))")
        } else {
            Text("Wacht op een Teams-call")
        }
        if controller.activeRecording != nil {
            Button("Opname stoppen") { controller.stopRecordingByHand() }
            Button("Opname stoppen en verwijderen") { controller.discardRecording() }
        }
        if let error = controller.lastError {
            Text(error)
        }
        Divider()
        Button("Opnames tonen") {
            WindowFront.bring(identifierContaining: "recordings") { openWindow(id: "recordings") }
        }
        Button("Opnamemap openen") {
            try? FileManager.default.createDirectory(at: controller.store.root, withIntermediateDirectories: true)
            NSWorkspace.shared.open(controller.store.root)
        }
        Divider()
        Button("Instellingen…") {
            WindowFront.bring(identifierContaining: "Settings") { openSettings() }
        }
        if let update = updater.available {
            Button(updater.isInstalling
                   ? String(localized: "Update \(update.version.description) wordt geïnstalleerd…")
                   : String(localized: "Update \(update.version.description) installeren")) {
                Task { await updater.install() }
            }
            .disabled(updater.isInstalling)
        } else {
            Button(updater.status == .checking ? String(localized: "Controleren op updates…") : String(localized: "Controleer op updates")) {
                Task {
                    await updater.check()
                    // The menu is closed by now, so the result comes as a notification.
                    if updater.status == .upToDate {
                        Notifier.show(String(localized: "Geen update"), String(localized: "Je hebt de nieuwste versie (\(updater.currentVersion))."))
                    }
                }
            }
            .disabled(updater.status == .checking)
        }
        Divider()
        Button("Stoppen") { NSApp.terminate(nil) }
    }
}
