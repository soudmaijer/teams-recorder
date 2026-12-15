import AppKit
import SwiftUI
import TeamsRecorderCore

struct MenuContent: View {
    @ObservedObject var controller: RecordingController
    @ObservedObject var updater: Updater
    @ObservedObject var transcription: TranscriptionService
    @ObservedObject var summaries: SummaryService
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if let recording = controller.activeRecording {
            Text("Opname loopt sinds \(recording.metadata.startedAt.formatted(date: .omitted, time: .shortened))")
        } else if controller.isCallWithoutRecording {
            Text("Call loopt, opname gestopt")
        } else {
            Text("Wacht op een Teams-call")
        }
        if let error = controller.lastError {
            Text(error.title)
        }
        runningJobs
        Divider()
        // Always first, whether or not a call is recorded: you find them without looking.
        Button("Opnames tonen") {
            WindowFront.bring(identifierContaining: "recordings") { openWindow(id: "recordings") }
        }
        Button("Opnamemap openen") {
            try? FileManager.default.createDirectory(at: controller.store.root, withIntermediateDirectories: true)
            NSWorkspace.shared.open(controller.store.root)
        }
        // The buttons for the running call in a block of their own, away from Opnames tonen.
        if controller.activeRecording != nil {
            Divider()
            Button("Opname stoppen") { controller.stopRecordingByHand() }
            Button("Opname stoppen en verwijderen") { controller.discardRecording() }
        } else if controller.isCallWithoutRecording {
            Divider()
            Button("Deze call toch opnemen") { controller.recordCurrentCall() }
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
                Task { await UpdateDialog.checkAndAsk(updater) }
            }
            .disabled(updater.status == .checking)
        }
        Divider()
        Button("Over Teams Recorder") { AboutPanel.show() }
        Button("Teams Recorder stoppen") { NSApp.terminate(nil) }
    }

    /// What is being transcribed or summarized now, or waits for its turn. Hidden when nothing runs.
    @ViewBuilder private var runningJobs: some View {
        let jobs = RunningJobs.list(transcriptions: transcription.status, summaries: summaries.status, at: Date())
        if !jobs.isEmpty {
            Divider()
            Text("Bezig")
            ForEach(jobs, id: \.self) { job in
                Button("\(job.kind.label): \(title(of: job)) · \(job.progress)" as String) {
                    WindowFront.bring(identifierContaining: "recordings") { openWindow(id: "recordings") }
                }
            }
        }
    }

    private func title(of job: RunningJob) -> String {
        controller.recordings.first { $0.id == job.recordingID }?.metadata.displayTitle ?? String(localized: "Teams-call")
    }
}
