import AppKit
import SwiftUI

struct MenuContent: View {
    @ObservedObject var controller: RecordingController
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let recording = controller.activeRecording {
            Text("Opname loopt sinds \(recording.metadata.startedAt.formatted(date: .omitted, time: .shortened))")
        } else {
            Text("Wacht op een Teams-call")
        }
        if let error = controller.lastError {
            Text(error)
        }
        Divider()
        Button("Opnames tonen") {
            openWindow(id: "recordings")
            NSApp.activate(ignoringOtherApps: true)
        }
        Button("Opnamemap openen") {
            try? FileManager.default.createDirectory(at: controller.store.root, withIntermediateDirectories: true)
            NSWorkspace.shared.open(controller.store.root)
        }
        SettingsLink { Text("Instellingen…") }
        Divider()
        Button("Stoppen") { NSApp.terminate(nil) }
    }
}
