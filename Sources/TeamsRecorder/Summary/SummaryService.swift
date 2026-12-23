import Combine
import Foundation
import OSLog
import TeamsRecorderCore

/// Summarizes transcripts with the configured chat model.
@MainActor
final class SummaryService: ObservableObject {
    typealias Status = JobStatus<SummaryProgress>

    @Published private(set) var status: [String: Status] = [:]
    /// Bumped after a summary is saved, so views reload it.
    @Published private(set) var revision = 0

    private let store: RecordingStore
    private let settings: SettingsStore
    private let models: ModelLibrary
    private let llamaServer = LlamaServer()
    let hardware = MacHardware.current
    private var settingsForwarding: AnyCancellable?
    private let summaries = RecordingCache<Summary>()
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "summary")

    init(store: RecordingStore, settings: SettingsStore, models: ModelLibrary) {
        self.store = store
        self.settings = settings
        self.models = models
        settingsForwarding = forwardChanges(of: settings, and: models)
    }

    /// The saved summary. It is read from disk once, until it is saved again or forgotten.
    func summary(for recording: Recording) -> Summary? {
        summaries.value(for: recording.id) { store.loadSummary(for: recording) }
    }

    /// Drops what was read for a recording that was deleted, so a new recording with the same folder name starts clean.
    func forget(_ recording: Recording) {
        summaries.remove(recording.id)
    }

    private func summarySaved(for recording: Recording) {
        forget(recording)
        revision += 1
    }

    /// Find and replace in the saved summary, for example a misheard name.
    func replace(_ find: String, with replacement: String, wholeWords: Bool, in recording: Recording) {
        guard var summary = self.summary(for: recording) else { return }
        let result = TextReplacement.replace(find, with: replacement, in: summary.markdown, wholeWords: wholeWords)
        guard result.count > 0 else { return }
        summary.markdown = result.text
        do {
            try store.saveSummary(summary, for: recording)
            summarySaved(for: recording)
            logger.info("Replaced \(result.count, privacy: .public) matches in a summary")
        } catch {
            status[recording.id] = .failed(ErrorLog.shared.record(error, area: .summary))
        }
    }

    /// Stops a running built-in model, so its files can be removed.
    func releaseLocalModel() {
        llamaServer.stop()
    }

    var isBusy: Bool {
        status.values.contains { $0.isRunning }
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

    /// The detected languages per track, to choose the summary language.
    func transcriptTracks(of recording: Recording) -> [TrackTranscription]? {
        store.loadTranscript(for: recording)?.languageTracks
    }

    var defaultChoice: EngineChoice? {
        EngineChoices.resolve(settings.summary.defaultChoice, in: choices)
    }

    /// Whether a built-in model will read this meeting in parts. Nil for a provider: that only shows when its context is too small.
    func readsInParts(_ recording: Recording, using choice: EngineChoice?) -> Bool {
        guard let choice, choice.isLocal, let transcript = store.loadTranscript(for: recording) else { return false }
        let names = SpeakerNames.forMeeting(recording.metadata, myName: settings.myName, transcript: transcript)
        let plan = ContextPlanner.localPlan(
            transcriptTokens: ContextPlanner.estimatedTokens(transcript.compactLines(names: names).joined(separator: "\n")),
            meetingMinutes: (recording.metadata.duration ?? 0) / 60,
            hardware: hardware,
            readsLongMeetingsWhole: LocalChatModel.named(choice.model)?.readsLongMeetingsWhole ?? false
        )
        if case .inParts = plan { return true }
        return false
    }

    /// Summarizes a recording whose automatic transcript was just saved, when that setting is on.
    func summarizeAutomatically(_ recording: Recording) {
        guard AutoProcessing().summarizes else { return }
        guard let choice = defaultChoice else {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .summary, title: String(localized: "Automatisch samenvatten kan niet: kies een standaardmodel."))))
            return
        }
        let language = SummaryLanguage.Choice.automatic.resolve(tracks: transcriptTracks(of: recording), appLanguage: AppLanguage.current)
        summarize(recording, using: choice, language: language)
    }

    func summarize(_ recording: Recording, using choice: EngineChoice, language: String, focus: String? = nil) {
        if status[recording.id]?.isRunning == true { return }
        guard let transcript = store.loadTranscript(for: recording) else {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .summary, title: String(localized: "Maak eerst een transcript."))))
            return
        }
        // A model asked to summarize nothing invents a meeting.
        guard !transcript.segments.isEmpty else {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .summary, title: String(localized: "Het transcript is leeg: er is niets om samen te vatten."))))
            return
        }
        let configuration = settings.summary
        let managedModel = choice.isLocal ? LocalChatModel.named(choice.model) : nil
        let provider = settings.provider(id: choice.source)
        if managedModel == nil && provider == nil {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .summary, title: String(localized: "De provider van dit model bestaat niet meer. Kies een ander model."))))
            return
        }
        guard let configuredURL = URL(string: provider?.baseURL ?? "http://127.0.0.1") else {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .summary, title: String(localized: "De URL van \(provider?.name ?? String(localized: "de provider")) is ongeldig."))))
            return
        }
        let apiKey = provider.map { settings.apiKey(for: $0.id) } ?? ""
        let engine = EngineChoices.label(for: choice, providers: settings.providers)

        status[recording.id] = .running(SummaryProgress())
        let names = SpeakerNames.forMeeting(recording.metadata, myName: settings.myName, transcript: transcript)
        let request = SummaryRequest(
            recording: recording, names: names, transcriptLines: transcript.compactLines(names: names),
            instructions: SummaryFocus.instructions(SummaryLanguage.instructions(configuration.instructions, language: language), focus: focus),
            language: language, focus: SummaryFocus.cleaned(focus),
            model: choice.model, managedModel: managedModel, baseURL: configuredURL, apiKey: apiKey,
            provider: provider
        )

        // Built-in models share one llama-server, so their summaries wait for each other.
        let previous = managedModel == nil ? nil : lastLocalSummary
        let work = Task {
            await previous?.value
            do {
                logger.info("Summarizing \(recording.id, privacy: .public) with \(engine, privacy: .public)")
                let markdown = try await summarize(request)
                try store.saveSummary(Summary(markdown: markdown, engine: engine, createdAt: Date(), language: language, focus: SummaryFocus.cleaned(focus)), for: recording)
                status[recording.id] = nil
                summarySaved(for: recording)
            } catch {
                logger.error("Summary failed: \(error.localizedDescription, privacy: .public)")
                status[recording.id] = .failed(ErrorLog.shared.record(error, area: .summary))
            }
        }
        if managedModel != nil { lastLocalSummary = work }
    }

    /// The newest summary with a built-in model; the next one starts after it.
    private var lastLocalSummary: Task<Void, Never>?

    /// Everything one summary needs, gathered before the work starts.
    private struct SummaryRequest {
        let recording: Recording
        let names: SpeakerNames
        let transcriptLines: [String]
        let instructions: String
        /// The language code the summary is written in.
        let language: String
        let focus: String?
        let model: String
        /// Set for a built-in model: the app runs llama-server for it.
        let managedModel: LocalChatModel?
        let baseURL: URL
        let apiKey: String
        /// The provider's API and key headers; nil for a built-in model.
        let provider: Provider?
    }

    /// The whole transcript in one request when it fits. Otherwise a built-in model first gets a larger context
    /// (when this Mac has the memory), and as a last resort the transcript is summarized in parts.
    private func summarize(_ request: SummaryRequest) async throws -> String {
        let transcript = request.transcriptLines.joined(separator: "\n")
        if let managedModel = request.managedModel {
            let plan = ContextPlanner.localPlan(
                transcriptTokens: ContextPlanner.estimatedTokens(transcript),
                meetingMinutes: (request.recording.metadata.duration ?? 0) / 60,
                hardware: hardware,
                readsLongMeetingsWhole: managedModel.readsLongMeetingsWhole
            )
            logger.notice("Summary plan for \(request.recording.id, privacy: .public): \(String(describing: plan), privacy: .public)")
            switch plan {
            case .whole(let contextSize):
                let client = try await localClient(managedModel, contextSize: contextSize, for: request.recording.id)
                defer { llamaServer.finishedRequest() }
                do {
                    return try await complete(wholeMessages(request, transcript), with: client, for: request.recording.id)
                } catch ChatRequestError.contextTooLong {
                    // The estimate was too low: fall back to parts in the largest context.
                    let maximum = ContextPlanner.maximumContextSize(on: hardware)
                    return try await summarizeInParts(request, client: try await localClient(managedModel, contextSize: maximum, for: request.recording.id),
                                                      partTokens: maximum - 8_000)
                }
            case .inParts(let contextSize, let partTokens):
                let client = try await localClient(managedModel, contextSize: contextSize, for: request.recording.id)
                defer { llamaServer.finishedRequest() }
                return try await summarizeInParts(request, client: client, partTokens: partTokens)
            }
        }

        var client = ChatCompletionClient(baseURL: request.baseURL, model: request.model, apiKey: request.apiKey)
        if let provider = request.provider { client.provider = provider }
        if let contextSize = await client.ollamaContextSize() {
            logger.notice("Ollama runs \(request.model, privacy: .public) with a context of \(contextSize)")
            switch OllamaContext.plan(transcriptTokens: ContextPlanner.estimatedTokens(transcript), contextSize: contextSize) {
            case .whole: break
            case .inParts(let partTokens): return try await summarizeInParts(request, client: client, partTokens: partTokens)
            case .contextTooSmall:
                throw ChatCompletionParser.Failure(message: String(localized: "De context van Ollama is te klein voor deze meeting (\(contextSize) tokens). Start Ollama met OLLAMA_CONTEXT_LENGTH=32768."))
            }
        }
        do {
            return try await complete(wholeMessages(request, transcript), with: client, for: request.recording.id)
        } catch ChatRequestError.contextTooLong {
            logger.notice("Transcript too long for \(request.model, privacy: .public), summarizing in parts")
            return try await summarizeInParts(request, client: client, partTokens: ContextPlanner.providerPartTokens)
        }
    }

    private func localClient(_ model: LocalChatModel, contextSize: Int, for id: String) async throws -> ChatCompletionClient {
        update(id) { $0.phase = .loadingModel(name: model.id, contextSize: contextSize) }
        let baseURL = try await llamaServer.baseURL(for: model, file: models.file(for: model), contextSize: contextSize)
        return ChatCompletionClient(baseURL: baseURL, model: model.id, apiKey: "", reportsPromptProgress: true)
    }

    private func wholeMessages(_ request: SummaryRequest, _ transcript: String) -> [ChatMessage] {
        SummaryPrompt.messages(instructions: request.instructions, metadata: request.recording.metadata, transcript: transcript, names: request.names)
    }

    private func summarizeInParts(_ request: SummaryRequest, client: ChatCompletionClient, partTokens: Int) async throws -> String {
        let parts = TranscriptParts.split(request.transcriptLines, maxTokens: partTokens)
        let id = request.recording.id
        logger.notice("Summarizing \(id, privacy: .public) in \(parts.count) parts")
        var notes: [String] = []
        // Each part passes on the people it found, so names and roles stay the same in the next part.
        var context = PartContext(focus: request.focus)
        for (index, part) in parts.enumerated() {
            update(id) { $0.part = (index + 1, parts.count) }
            let note = try await complete(
                SummaryPrompt.partMessages(metadata: request.recording.metadata, part: part, number: index + 1, of: parts.count,
                                           language: request.language, names: request.names, context: context),
                with: client, for: id
            )
            notes.append(note)
            context = context.adding(notes: note)
        }
        logger.notice("Parts passed on \(context.people.count, privacy: .public) people")
        update(id) { $0.part = nil; $0.phase = .combining }
        let combined = try await complete(
            SummaryPrompt.combineMessages(instructions: request.instructions, metadata: request.recording.metadata, notes: notes, language: request.language, names: request.names),
            with: client, for: id, isCombining: true
        )
        return try await reviewed(combined, context: context, request: request, client: client)
    }

    /// The parts were written apart, so the combined summary gets one check for consistency.
    /// A failed or shortened check keeps the combined summary.
    private func reviewed(_ summary: String, context: PartContext, request: SummaryRequest, client: ChatCompletionClient) async throws -> String {
        let id = request.recording.id
        do {
            let result = try await complete(SummaryReview.messages(summary: summary, context: context, language: request.language),
                                            with: client, for: id, phase: .reviewing)
            let accepted = SummaryReview.accepted(original: summary, reviewed: result)
            logger.notice("Review of \(id, privacy: .public): \(accepted == summary ? "kept original" : "accepted", privacy: .public), words \(SummaryProgress.wordCount(summary), privacy: .public) -> \(SummaryProgress.wordCount(result), privacy: .public)")
            return accepted
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            logger.error("Review failed, keeping the combined summary: \(error.localizedDescription, privacy: .public)")
            return summary
        }
    }

    /// One request, with its progress shown: reading the prompt, then writing.
    /// `phase` replaces the reading and writing steps by one fixed step, such as combining or reviewing.
    private func complete(_ messages: [ChatMessage], with client: ChatCompletionClient, for id: String, isCombining: Bool = false,
                          phase fixedPhase: SummaryProgress.Phase? = nil) async throws -> String {
        let fixedPhase = fixedPhase ?? (isCombining ? .combining : nil)
        let isCombining = fixedPhase != nil
        update(id) { $0.phase = fixedPhase ?? .reading(fraction: nil) }
        var written = ""
        return try await client.complete(messages) { event in
            switch event {
            case .promptProgress(let processed, let total) where total > 0 && !isCombining:
                self.update(id) { $0.phase = .reading(fraction: Double(processed) / Double(total)) }
            case .content(let text):
                written += text
                if !isCombining {
                    self.update(id) { $0.phase = .writing(words: SummaryProgress.wordCount(written)) }
                }
            default: break
            }
        }
    }

    private func update(_ id: String, _ change: (inout SummaryProgress) -> Void) {
        guard case .running(var progress) = status[id] else { return }
        change(&progress)
        status[id] = .running(progress)
    }
}
