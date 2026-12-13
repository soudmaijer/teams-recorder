import SwiftUI
import TeamsRecorderCore

@main
struct TeamsRecorderApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var controller: RecordingController
    @StateObject private var settings: SettingsStore
    @StateObject private var models: ModelLibrary
    @StateObject private var transcription: TranscriptionService
    @StateObject private var summaries: SummaryService
    @StateObject private var updater: Updater
    @StateObject private var graphAccount: GraphAccount
    @StateObject private var upcoming: UpcomingMeetingsStore

    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--screenshots"), index + 1 < CommandLine.arguments.count {
            ScreenshotRenderer.run(outputDirectory: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
        let store = RecordingStore()
        let settings = SettingsStore()
        let models = ModelLibrary()
        let controller = RecordingController(store: store)
        let graphAccount = GraphAccount()
        controller.outlookEvents = { [weak graphAccount] start in await graphAccount?.meetingEvents(aroundCallStart: start) ?? [] }
        controller.outlookEventsBetween = { [weak graphAccount] start, end in await graphAccount?.meetingEvents(from: start, to: end) ?? [] }
        let updater = Updater(isRecording: { [weak controller] in controller?.activeRecording != nil })
        updater.start()
        _controller = StateObject(wrappedValue: controller)
        _updater = StateObject(wrappedValue: updater)
        _graphAccount = StateObject(wrappedValue: graphAccount)
        _upcoming = StateObject(wrappedValue: UpcomingMeetingsStore(graphAccount: graphAccount))
        _settings = StateObject(wrappedValue: settings)
        _models = StateObject(wrappedValue: models)
        _transcription = StateObject(wrappedValue: TranscriptionService(store: store, settings: settings, models: models))
        _summaries = StateObject(wrappedValue: SummaryService(store: store, settings: settings, models: models))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller, updater: updater)
        } label: {
            Image(systemName: controller.activeRecording == nil ? "waveform" : "record.circle.fill")
                .modifier(RecordingsWindowOpener())
        }

        Window("Opnames", id: "recordings") {
            RecordingsView(controller: controller, transcription: transcription, summaries: summaries, upcoming: upcoming)
        }

        Settings {
            SettingsView(settings: settings, updater: updater, models: models, transcription: transcription, summaries: summaries, graphAccount: graphAccount)
        }
    }
}
