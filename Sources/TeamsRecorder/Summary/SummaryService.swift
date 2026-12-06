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
    private var subscriptions: Set<AnyCancellable> = []
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "summary")

    init(store: RecordingStore, settings: SettingsStore) {
        self.store = store
        self.settings = settings
        // `choices` comes from Settings: views that show it must update when Settings change.
        settings.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
    }

    func summary(for recording: Recording) -> Summary? {
        store.loadSummary(for: recording)
    }

    /// What you can pick per meeting: the local, then the remote models from Settings.
    var choices: [EngineChoiceGroup] { settings.summary.choices }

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
        guard let baseURL = URL(string: configuration.baseURL(for: choice)) else {
            status[recording.id] = .failed("De URL van de samenvattings-provider is ongeldig.")
            return
        }
        if choice.provider == .remote && settings.summaryAPIKey.isEmpty {
            status[recording.id] = .failed("Vul de API-sleutel voor samenvattingen in bij Instellingen.")
            return
        }

        status[recording.id] = .running
        let client = ChatCompletionClient(
            baseURL: baseURL,
            model: choice.model,
            apiKey: choice.provider == .remote ? settings.summaryAPIKey : ""
        )
        let messages = SummaryPrompt.messages(
            instructions: configuration.instructions, metadata: recording.metadata, transcript: transcript
        )

        Task {
            do {
                logger.info("Summarizing \(recording.id, privacy: .public) with \(choice.description, privacy: .public)")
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
