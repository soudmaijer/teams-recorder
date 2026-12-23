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
    private let floatingRecorder: FloatingRecorder

    init() {
        if let index = CommandLine.arguments.firstIndex(of: "--screenshots"), index + 1 < CommandLine.arguments.count {
            ScreenshotRenderer.run(outputDirectory: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        }
        if CommandLine.arguments.contains("--check-audio-formats") {
            MicrophoneFormatCheck.run()
        }
        if CommandLine.arguments.contains("--check-responsiveness") {
            ResponsivenessCheck.run()
        }
        if CommandLine.arguments.contains("--check-floating") {
            FloatingRecorderCheck.run()
        }
        let store = RecordingStore()
        let settings = SettingsStore()
        let models = ModelLibrary()
        let controller = RecordingController(store: store)
        let graphAccount = GraphAccount()
        controller.outlookEvents = { [weak graphAccount] start in await graphAccount?.meetingEvents(aroundCallStart: start) ?? [] }
        controller.outlookEventsBetween = { [weak graphAccount] start, end in await graphAccount?.meetingEvents(from: start, to: end) ?? [] }
        let transcription = TranscriptionService(store: store, settings: settings, models: models)
        let summaries = SummaryService(store: store, settings: settings, models: models)
        // An update restarts the app, which would end these jobs.
        let updater = Updater(isBusy: { [weak controller, weak transcription, weak summaries] in
            controller?.isBusy == true
                || transcription?.status.values.contains(where: \.isRunning) == true
                || summaries?.status.values.contains(where: \.isRunning) == true
        })
        updater.start()
        AppDelegate.beforeQuit = { [weak controller] in controller?.finishBeforeQuit() }
        floatingRecorder = FloatingRecorder(controller: controller)
        _controller = StateObject(wrappedValue: controller)
        _updater = StateObject(wrappedValue: updater)
        _graphAccount = StateObject(wrappedValue: graphAccount)
        _upcoming = StateObject(wrappedValue: UpcomingMeetingsStore(graphAccount: graphAccount))
        _settings = StateObject(wrappedValue: settings)
        _models = StateObject(wrappedValue: models)
        controller.onRecordingSaved = { [weak transcription] in transcription?.transcribeAutomatically($0) }
        transcription.onSpeakersRenumbered = { [weak controller] in controller?.setSpeakerNames($0, to: $1) }
        transcription.onAutomaticTranscript = { [weak summaries] in summaries?.summarizeAutomatically($0) }
        _transcription = StateObject(wrappedValue: transcription)
        _summaries = StateObject(wrappedValue: summaries)
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContent(controller: controller, updater: updater, transcription: transcription, summaries: summaries)
        } label: {
            HStack {
                Image(nsImage: MenuBarIcon.image(isRecording: controller.activeRecording != nil))
                if let text = RunningJobs.menuBarText(RunningJobs.list(transcriptions: transcription.status, summaries: summaries.status, at: Date())) {
                    Text(text)
                }
            }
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
