import Combine
import Foundation
import OSLog
import TeamsRecorderCore

/// Summarizes transcripts with the configured chat model.
@MainActor
final class SummaryService: ObservableObject {
    enum Status: Equatable {
        /// What is happening now, for example "Deel 2 van 3 samenvatten".
        case running(String)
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
        return EngineChoices.grouped(
            local: downloaded,
            providers: settings.providers.map { ($0, settings.summary.providerModels[$0.id] ?? []) }
        )
    }

    var defaultChoice: EngineChoice? {
        EngineChoices.resolve(settings.summary.defaultChoice, in: choices)
    }

    func summarize(_ recording: Recording, using choice: EngineChoice) {
        if case .running = status[recording.id] { return }
        guard let transcript = store.loadTranscript(for: recording) else {
            status[recording.id] = .failed(String(localized: "Maak eerst een transcript."))
            return
        }
        let configuration = settings.summary
        let managedModel = choice.isLocal ? LocalChatModel.named(choice.model) : nil
        let provider = settings.provider(id: choice.source)
        if managedModel == nil && provider == nil {
            status[recording.id] = .failed(String(localized: "De provider van dit model bestaat niet meer. Kies een ander model."))
            return
        }
        guard let configuredURL = URL(string: provider?.baseURL ?? "http://127.0.0.1") else {
            status[recording.id] = .failed(String(localized: "De URL van \(provider?.name ?? String(localized: "de provider")) is ongeldig."))
            return
        }
        let apiKey = provider.map { settings.apiKey(for: $0.id) } ?? ""
        let engine = EngineChoices.label(for: choice, providers: settings.providers)

        status[recording.id] = .running(String(localized: "Samenvatting maken"))
        let request = SummaryRequest(
            recording: recording, transcriptLines: transcript.compactLines(), instructions: configuration.instructions,
            model: choice.model, managedModel: managedModel, baseURL: configuredURL, apiKey: apiKey
        )

        Task {
            do {
                logger.info("Summarizing \(recording.id, privacy: .public) with \(engine, privacy: .public)")
                let markdown = try await summarize(request)
                try store.saveSummary(Summary(markdown: markdown, engine: engine, createdAt: Date()), for: recording)
                status[recording.id] = nil
                revision += 1
            } catch {
                logger.error("Summary failed: \(error.localizedDescription, privacy: .public)")
                status[recording.id] = .failed(error.localizedDescription)
            }
        }
    }

    /// Everything one summary needs, gathered before the work starts.
    private struct SummaryRequest {
        let recording: Recording
        let transcriptLines: [String]
        let instructions: String
        let model: String
        /// Set for a built-in model: the app runs llama-server for it.
        let managedModel: LocalChatModel?
        let baseURL: URL
        let apiKey: String
    }

    /// The whole transcript in one request when it fits. Otherwise a built-in model first gets a larger context
    /// (when this Mac has the memory), and as a last resort the transcript is summarized in parts.
    private func summarize(_ request: SummaryRequest) async throws -> String {
        let transcript = request.transcriptLines.joined(separator: "\n")
        if let managedModel = request.managedModel {
            let plan = ContextPlanner.localPlan(transcriptTokens: ContextPlanner.estimatedTokens(transcript), hardware: hardware)
            logger.notice("Summary plan for \(request.recording.id, privacy: .public): \(String(describing: plan), privacy: .public)")
            switch plan {
            case .whole(let contextSize):
                let client = try await localClient(managedModel, contextSize: contextSize)
                defer { llamaServer.finishedRequest() }
                do {
                    return try await client.complete(wholeMessages(request, transcript))
                } catch ChatRequestError.contextTooLong {
                    // The estimate was too low: fall back to parts in the largest context.
                    let maximum = ContextPlanner.maximumContextSize(on: hardware)
                    return try await summarizeInParts(request, client: try await localClient(managedModel, contextSize: maximum),
                                                      partTokens: maximum - 8_000)
                }
            case .inParts(let contextSize, let partTokens):
                let client = try await localClient(managedModel, contextSize: contextSize)
                defer { llamaServer.finishedRequest() }
                return try await summarizeInParts(request, client: client, partTokens: partTokens)
            }
        }

        let client = ChatCompletionClient(baseURL: request.baseURL, model: request.model, apiKey: request.apiKey)
        do {
            return try await client.complete(wholeMessages(request, transcript))
        } catch ChatRequestError.contextTooLong {
            logger.notice("Transcript too long for \(request.model, privacy: .public), summarizing in parts")
            return try await summarizeInParts(request, client: client, partTokens: ContextPlanner.providerPartTokens)
        }
    }

    private func localClient(_ model: LocalChatModel, contextSize: Int) async throws -> ChatCompletionClient {
        let baseURL = try await llamaServer.baseURL(for: model, file: models.file(for: model), contextSize: contextSize)
        return ChatCompletionClient(baseURL: baseURL, model: model.id, apiKey: "")
    }

    private func wholeMessages(_ request: SummaryRequest, _ transcript: String) -> [ChatMessage] {
        SummaryPrompt.messages(instructions: request.instructions, metadata: request.recording.metadata, transcript: transcript)
    }

    private func summarizeInParts(_ request: SummaryRequest, client: ChatCompletionClient, partTokens: Int) async throws -> String {
        let parts = TranscriptParts.split(request.transcriptLines, maxTokens: partTokens)
        let id = request.recording.id
        logger.notice("Summarizing \(id, privacy: .public) in \(parts.count) parts")
        var notes: [String] = []
        for (index, part) in parts.enumerated() {
            status[id] = .running(String(localized: "Deel \(index + 1) van \(parts.count) samenvatten"))
            notes.append(try await client.complete(
                SummaryPrompt.partMessages(metadata: request.recording.metadata, part: part, number: index + 1, of: parts.count)
            ))
        }
        status[id] = .running(String(localized: "Delen samenvoegen"))
        return try await client.complete(
            SummaryPrompt.combineMessages(instructions: request.instructions, metadata: request.recording.metadata, notes: notes)
        )
    }
}
