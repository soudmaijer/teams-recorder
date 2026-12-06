import Combine
import Foundation
import OSLog
import TeamsRecorderCore

/// Summarizes transcripts with the configured chat model.
@MainActor
final class SummaryService: ObservableObject {
    enum Status: Equatable {
        case running
        case failed(String)
    }

    @Published private(set) var status: [String: Status] = [:]
    /// Bumped after a summary is saved, so views reload it.
    @Published private(set) var revision = 0

    private let store: RecordingStore
    private let settings: SettingsStore
    private let models: ModelLibrary
    private let llamaServer = LlamaServer()
    let hardware = MacHardware.current
    private var subscriptions: Set<AnyCancellable> = []
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "summary")

    init(store: RecordingStore, settings: SettingsStore, models: ModelLibrary) {
        self.store = store
        self.settings = settings
        self.models = models
        // `choices` comes from Settings and the downloaded models: views that show it must update when those change.
        Publishers.Merge(settings.objectWillChange, models.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
    }

    func summary(for recording: Recording) -> Summary? {
        store.loadSummary(for: recording)
    }

    /// Chat models this Mac can run, whether downloaded or not.
    var supportedLocalModels: [LocalChatModel] { LocalChatModelAdvisor.supported(on: hardware) }

    /// What you can pick per meeting: downloaded local models, models of your own server, then the remote models.
    var choices: [EngineChoiceGroup] {
        let downloaded = supportedLocalModels.filter(models.isDownloaded).map(\.id)
        return settings.summary.choices(managedLocal: downloaded)
    }

    var defaultChoice: EngineChoice? {
        EngineChoices.resolve(settings.summary.defaultChoice, in: choices)
    }

    func summarize(_ recording: Recording, using choice: EngineChoice) {
        guard status[recording.id] != .running else { return }
        guard let transcript = store.loadTranscript(for: recording) else {
            status[recording.id] = .failed("Maak eerst een transcript.")
            return
        }
        let configuration = settings.summary
        let managedModel = choice.provider == .local ? LocalChatModel.named(choice.model) : nil
        guard let configuredURL = URL(string: configuration.baseURL(for: choice)) else {
            status[recording.id] = .failed("De URL van de samenvattings-provider is ongeldig.")
            return
        }
        if choice.provider == .remote && settings.summaryAPIKey.isEmpty {
            status[recording.id] = .failed("Vul de API-sleutel voor samenvattingen in bij Instellingen.")
            return
        }

        status[recording.id] = .running
        let messages = SummaryPrompt.messages(
            instructions: configuration.instructions, metadata: recording.metadata, transcript: transcript
        )

        Task {
            do {
                logger.info("Summarizing \(recording.id, privacy: .public) with \(choice.description, privacy: .public)")
                var baseURL = configuredURL
                if let managedModel {
                    baseURL = try await llamaServer.baseURL(for: managedModel, file: models.file(for: managedModel))
                }
                defer { if managedModel != nil { llamaServer.finishedRequest() } }
                let client = ChatCompletionClient(
                    baseURL: baseURL,
                    model: choice.model,
                    apiKey: choice.provider == .remote ? settings.summaryAPIKey : ""
                )
                let markdown = try await client.complete(messages)
                try store.saveSummary(
                    Summary(markdown: markdown, engine: choice.description, createdAt: Date()), for: recording
                )
                status[recording.id] = nil
                revision += 1
            } catch {
                logger.error("Summary failed: \(error.localizedDescription, privacy: .public)")
                status[recording.id] = .failed(error.localizedDescription)
            }
        }
    }
}
