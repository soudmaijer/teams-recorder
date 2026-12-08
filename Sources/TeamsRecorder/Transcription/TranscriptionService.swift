import Combine
import Foundation
import OSLog
import TeamsRecorderCore

/// Transcribes recordings in the background, one at a time.
@MainActor
final class TranscriptionService: ObservableObject {
    enum Status: Equatable {
        case running(TranscriptionProgress)
        case failed(String)
    }

    @Published private(set) var status: [String: Status] = [:]
    /// Bumped after a transcript is saved, so views reload it.
    @Published private(set) var revision = 0

    private let store: RecordingStore
    private let settings: SettingsStore
    private let models: ModelLibrary
    let hardware = MacHardware.current
    private var queue: [QueuedTranscription] = []

    private struct QueuedTranscription {
        let recording: Recording
        let language: TranscriptionLanguage
        let choice: EngineChoice
        let speakerThreshold: Double
    }
    private var isWorking = false
    private var subscriptions: Set<AnyCancellable> = []
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "transcription")

    init(store: RecordingStore, settings: SettingsStore, models: ModelLibrary) {
        self.store = store
        self.settings = settings
        self.models = models
        // `choices` comes from Settings and the downloaded models: views that show it must update when those change.
        Publishers.Merge(settings.objectWillChange, models.objectWillChange)
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &subscriptions)
    }

    func transcript(for recording: Recording) -> Transcript? {
        store.loadTranscript(for: recording)
    }

    /// What you can pick per meeting: downloaded local models, then the remote models from Settings.
    var choices: [EngineChoiceGroup] {
        let parakeet = LocalTranscriptionAdvisor.supportsParakeet(on: hardware) && models.isParakeetDownloaded
            ? [LocalTranscriptionAdvisor.parakeetID] : []
        return EngineChoices.grouped(
            local: parakeet + LocalWhisperModel.all.filter(models.isDownloaded).map(\.id),
            providers: settings.providers.map { ($0, settings.transcription.providerModels[$0.id] ?? []) }
        )
    }

    /// Writes transcript.md again with the current names, and reloads the views.
    func refreshNames(of recording: Recording) {
        guard let saved = store.list().first(where: { $0.id == recording.id }),
              let transcript = store.loadTranscript(for: saved) else { return }
        try? store.saveTranscript(transcript, for: saved, names: speakerNames(for: saved, transcript: transcript))
        revision += 1
    }

    /// Your name and, when known, the other person's, instead of "Ik" and "Anderen".
    /// - Parameter transcript: the transcript the names are for; nil loads the saved one.
    func speakerNames(for recording: Recording, transcript: Transcript? = nil) -> SpeakerNames {
        SpeakerNames.forMeeting(recording.metadata, myName: settings.myName, transcript: transcript ?? self.transcript(for: recording))
    }

    /// Whether other participants are told apart, so the merge threshold matters.
    var detectsSpeakers: Bool {
        settings.transcription.detectsSpeakers && hardware.isAppleSilicon
    }

    var defaultSpeakerThreshold: Double {
        settings.transcription.speakerMergeThreshold
    }

    var defaultChoice: EngineChoice? {
        EngineChoices.resolve(settings.transcription.defaultChoice, in: choices)
    }

    /// - Parameter speakerThreshold: how easily voices merge into one speaker for this meeting; nil uses the setting.
    func enqueue(_ recording: Recording, language: TranscriptionLanguage, using choice: EngineChoice, speakerThreshold: Double? = nil) {
        guard status[recording.id].map({ if case .running = $0 { true } else { false } }) != true else { return }
        status[recording.id] = .running(TranscriptionProgress())
        queue.append(QueuedTranscription(recording: recording, language: language, choice: choice,
                                         speakerThreshold: speakerThreshold ?? settings.transcription.speakerMergeThreshold))
        Task { await processQueue() }
    }

    private func processQueue() async {
        guard !isWorking else { return }
        isWorking = true
        while !queue.isEmpty {
            let next = queue.removeFirst()
            await transcribe(next.recording, language: next.language, choice: next.choice, speakerThreshold: next.speakerThreshold)
        }
        isWorking = false
    }

    private func transcribe(_ recording: Recording, language: TranscriptionLanguage, choice: EngineChoice, speakerThreshold: Double) async {
        let workDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("TeamsRecorder-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: workDirectory) }

        do {
            let transcriber = try makeTranscriber(choice)
            let engine = EngineChoices.label(for: choice, providers: settings.providers)
            logger.info("Transcribing \(recording.id, privacy: .public) with \(engine, privacy: .public)")

            let startedAt = Date()
            let others = try await transcribeTrack(recording.teamsAudioFile, of: recording, speaker: .others, startedAt: startedAt,
                                                   with: transcriber, language: language, in: workDirectory)
            let me = try await transcribeTrack(recording.microphoneAudioFile, of: recording, speaker: .me, startedAt: startedAt,
                                               with: transcriber, language: language, in: workDirectory)
            let otherSpeakers = await recognizeSpeakers(others, in: recording, startedAt: startedAt, threshold: speakerThreshold)

            let transcript = Transcript(
                segments: TranscriptMerger.merge(others: others, me: me, otherSpeakers: otherSpeakers),
                engine: engine,
                language: language.rawValue,
                createdAt: Date()
            )
            try store.saveTranscript(transcript, for: recording, names: speakerNames(for: recording, transcript: transcript))
            status[recording.id] = nil
            revision += 1
            logger.info("Transcript saved with \(transcript.segments.count) segments")
        } catch {
            logger.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
            status[recording.id] = .failed(error.localizedDescription)
        }
    }

    /// Numbers the other participants when there are several. A failure only costs the numbers, not the transcript.
    private func recognizeSpeakers(_ segments: [RawSegment], in recording: Recording, startedAt: Date, threshold: Double) async -> [Int?] {
        guard settings.transcription.detectsSpeakers, hardware.isAppleSilicon, !segments.isEmpty,
              FileManager.default.fileExists(atPath: recording.teamsAudioFile.path) else { return [] }
        status[recording.id] = .running(TranscriptionProgress(phase: .recognizingSpeakers, startedAt: startedAt))
        do {
            let turns = try await SpeakerDiarizer.shared.turns(in: recording.teamsAudioFile, threshold: threshold)
            let numbers = SpeakerAssignment.numbered(segments, turns: turns)
            logger.notice("Recognized \(Set(numbers.compactMap { $0 }).count) other speakers")
            return numbers
        } catch {
            logger.error("Speaker recognition failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func transcribeTrack(
        _ audio: URL, of recording: Recording, speaker: Speaker, startedAt: Date,
        with transcriber: Transcriber, language: TranscriptionLanguage, in workDirectory: URL
    ) async throws -> [RawSegment] {
        guard FileManager.default.fileExists(atPath: audio.path) else { return [] }
        let id = recording.id
        status[id] = .running(TranscriptionProgress(phase: .preparing, speaker: speaker, startedAt: startedAt))
        let trackDirectory = workDirectory.appendingPathComponent(speaker.rawValue)
        try FileManager.default.createDirectory(at: trackDirectory, withIntermediateDirectories: true)
        return try await transcriber.transcribe(audio, language: language, workDirectory: trackDirectory) { fraction in
            Task { @MainActor [weak self] in
                guard let self, case .running = self.status[id] else { return }
                self.status[id] = .running(TranscriptionProgress(phase: .transcribing(fraction: fraction), speaker: speaker, startedAt: startedAt))
            }
        }
    }

    private func makeTranscriber(_ choice: EngineChoice) throws -> Transcriber {
        // Parakeet reads the audio itself: it needs no ffmpeg.
        if choice.isLocal && choice.model == LocalTranscriptionAdvisor.parakeetID {
            guard models.isParakeetDownloaded else {
                throw RemoteTranscriber.Failure(message: String(localized: "Parakeet is niet gedownload. Download het in Instellingen."))
            }
            return ParakeetTranscriber()
        }
        let converter = try AudioConverter()
        if choice.isLocal {
            guard let model = LocalWhisperModel.named(choice.model), models.isDownloaded(model) else {
                throw RemoteTranscriber.Failure(message: String(localized: "Model \(choice.model) is niet gedownload. Download het in Instellingen."))
            }
            return try WhisperCppTranscriber(model: models.file(for: model), converter: converter)
        }
        guard let provider = settings.provider(id: choice.source), let baseURL = URL(string: provider.baseURL) else {
            throw RemoteTranscriber.Failure(message: String(localized: "De provider van dit model bestaat niet meer. Kies een ander model."))
        }
        return RemoteTranscriber(baseURL: baseURL, model: choice.model, apiKey: settings.apiKey(for: provider.id), converter: converter)
    }
}
