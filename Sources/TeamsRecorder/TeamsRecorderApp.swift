import SwiftUI
import TeamsRecorderCore

@main
struct TeamsRecorderApp: App {
    @StateObject private var controller: RecordingController
    @StateObject private var settings: SettingsStore
    @StateObject private var models: ModelLibrary
    @StateObject private var transcription: TranscriptionService
    @StateObject private var summaries: SummaryService

    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--screenshots"), index + 1 < CommandLine.arguments.count {
            ScreenshotRenderer.run(outputDirectory: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
        let store = RecordingStore()
        let settings = SettingsStore()
        let models = ModelLibrary()
        _controller = StateObject(wrappedValue: RecordingController(store: store))
        _settings = StateObject(wrappedValue: settings)
        _models = StateObject(wrappedValue: models)
        _transcription = StateObject(wrappedValue: TranscriptionService(store: store, settings: settings, models: models))
        _summaries = StateObject(wrappedValue: SummaryService(store: store, settings: settings))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller)
        } label: {
            Image(systemName: controller.activeRecording == nil ? "waveform" : "record.circle.fill")
        }

        Window("Opnames", id: "recordings") {
            RecordingsView(controller: controller, transcription: transcription, summaries: summaries)
        }

        Settings {
            SettingsView(settings: settings, models: models, transcription: transcription, summaries: summaries)
        }
    }
}
