import AVFoundation
import Combine
import Foundation
import OSLog
import TeamsRecorderCore

/// Transcribes recordings in the background, one at a time.
@MainActor
final class TranscriptionService: ObservableObject {
    /// True while a recording is waiting for or being transcribed.
    var isBusy: Bool {
        status.values.contains { $0.isRunning }
    }

    /// True while this recording is waiting for or being transcribed.
    func isRunning(_ recording: Recording) -> Bool {
        status[recording.id]?.isRunning ?? false
    }

    typealias Status = JobStatus<TranscriptionProgress>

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
        let automatic: Bool
    }
    /// Called after a transcript that was started automatically is saved.
    var onAutomaticTranscript: ((Recording) -> Void)?
    private var isWorking = false
    private var settingsForwarding: AnyCancellable?
    private let transcripts = RecordingCache<Transcript>()
    private let readable = RecordingCache<[TranscriptSegment]>()
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "transcription")

    init(store: RecordingStore, settings: SettingsStore, models: ModelLibrary) {
        self.store = store
        self.settings = settings
        self.models = models
        settingsForwarding = forwardChanges(of: settings, and: models)
    }

    /// The saved transcript. It is read from disk once, until it is saved again or forgotten.
    func transcript(for recording: Recording) -> Transcript? {
        transcripts.value(for: recording.id) { store.loadTranscript(for: recording) }
    }

    /// Whether a transcript was saved, without reading it.
    func hasTranscript(_ recording: Recording) -> Bool {
        FileManager.default.fileExists(atPath: recording.transcriptFile.path)
    }

    /// The segments as they are shown (`Transcript.readableSegments`), worked out once per saved transcript.
    func readableSegments(for recording: Recording) -> [TranscriptSegment] {
        readable.value(for: recording.id) { transcript(for: recording)?.readableSegments } ?? []
    }

    /// Drops what was read for a recording that was deleted, so a new recording with the same folder name starts clean.
    func forget(_ recording: Recording) {
        transcripts.remove(recording.id)
        readable.remove(recording.id)
    }

    private func transcriptSaved(for recording: Recording) {
        forget(recording)
        revision += 1
    }

    /// What you can pick per meeting: downloaded local models, then the remote models from Settings.
    var choices: [EngineChoiceGroup] {
        let parakeet = LocalTranscriptionAdvisor.supportsParakeet(on: hardware) && models.isParakeetDownloaded
        return EngineChoices.grouped(
            local: AutomaticEngine.localChoices(parakeet: parakeet, whisperModels: LocalWhisperModel.all.filter(models.isDownloaded).map(\.id)),
            providers: settings.providers.filter(\.kind.transcribes).map { ($0, settings.transcription.providerModels[$0.id] ?? []) }
        )
    }

    /// Writes transcript.md again with the current names, and reloads the views.
    func refreshNames(of recording: Recording) {
        guard let saved = store.recording(withID: recording.id),
              let transcript = store.loadTranscript(for: saved) else { return }
        try? store.saveTranscript(transcript, for: saved, names: speakerNames(for: saved, transcript: transcript))
        transcriptSaved(for: saved)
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

    /// Transcribes a just-saved recording with the default model, when that setting is on.
    func transcribeAutomatically(_ recording: Recording) {
        guard AutoProcessing().transcribes else { return }
        guard let choice = defaultChoice else {
            status[recording.id] = .failed(ErrorLog.shared.record(AppError(area: .transcription, title: String(localized: "Automatisch transcriberen kan niet: kies een standaardmodel."))))
            return
        }
        enqueue(recording, language: .automatic, using: choice, automatic: true)
    }

    /// - Parameter speakerThreshold: how easily voices merge into one speaker for this meeting; nil uses the setting.
    /// - Parameter automatic: started without a click, after the recording was saved.
    func enqueue(_ recording: Recording, language: TranscriptionLanguage, using choice: EngineChoice, speakerThreshold: Double? = nil, automatic: Bool = false) {
        guard !isRunning(recording) else { return }
        status[recording.id] = .running(TranscriptionProgress())
        queue.append(QueuedTranscription(recording: recording, language: language, choice: choice,
                                         speakerThreshold: speakerThreshold ?? settings.transcription.speakerMergeThreshold, automatic: automatic))
        Task { await processQueue() }
    }

    private func processQueue() async {
        guard !isWorking else { return }
        isWorking = true
        while !queue.isEmpty {
            let next = queue.removeFirst()
            let saved = await transcribe(next.recording, language: next.language, choice: next.choice, speakerThreshold: next.speakerThreshold)
            // Read again: the title or the names can have changed while it was transcribed.
            if saved && next.automatic { onAutomaticTranscript?(store.recording(withID: next.recording.id) ?? next.recording) }
        }
        isWorking = false
    }

    /// - Returns: whether the transcript was saved.
    private func transcribe(_ recording: Recording, language: TranscriptionLanguage, choice: EngineChoice, speakerThreshold: Double) async -> Bool {
        let workDirectory = FileManager.default.temporaryDirectory.appendingPathComponent("TeamsRecorder-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: workDirectory) }

        do {
            let startedAt = Date()
            let tracks = [
                TrackContext(audio: recording.teamsAudioFile, recording: recording, speaker: .others, startedAt: startedAt, workDirectory: workDirectory),
                TrackContext(audio: recording.microphoneAudioFile, recording: recording, speaker: .me, startedAt: startedAt, workDirectory: workDirectory),
            ]
            let available = tracks.filter { Self.hasAudio($0.audio) }
            guard !available.isEmpty else { throw AudioMissing() }
            let results: [TrackResult]
            let engine: String
            if AutomaticEngine.isAutomatic(choice) {
                let engines = try makeAutomaticEngines()
                logger.info("Transcribing \(recording.id, privacy: .public) with the automatic choice")
                var automatic: [TrackResult] = []
                for track in tracks {
                    automatic.append(try await transcribeAutomatically(track, language: language, engines: engines))
                }
                results = automatic
                engine = AutomaticEngine.label(tracks: automatic.compactMap(\.track), whisperModel: engines.whisperModel)
            } else {
                let transcriber = try makeTranscriber(choice)
                engine = EngineChoices.label(for: choice, providers: settings.providers)
                logger.info("Transcribing \(recording.id, privacy: .public) with \(engine, privacy: .public)")
                var fixed: [TrackResult] = []
                for track in tracks {
                    fixed.append(TrackResult(segments: try await transcribeTrack(track, with: transcriber, language: language.rawValue), track: nil))
                }
                results = fixed
            }
            let others = results[0].segments
            let otherSpeakers = await recognizeSpeakers(others, in: recording, startedAt: startedAt, threshold: speakerThreshold)
            let usedTracks = results.compactMap(\.track)

            let merged = TranscriptMerger.merge(others: others, me: results[1].segments, otherSpeakers: otherSpeakers)
            let transcript = Transcript(
                segments: await withoutAudioEcho(merged, in: recording),
                engine: engine,
                language: language.rawValue,
                createdAt: Date(),
                tracks: usedTracks.isEmpty ? nil : usedTracks
            )
            // Audio deleted while this ran gives an empty track: keep the transcript there is.
            guard available.allSatisfy({ Self.hasAudio($0.audio) }) else { throw AudioMissing() }
            var latest = store.recording(withID: recording.id) ?? recording
            let renumbered = renumberedNames(of: latest, for: transcript)
            if let renumbered { latest.metadata.setSpeakerNames(renumbered) }
            try store.saveTranscript(transcript, for: latest, names: speakerNames(for: latest, transcript: transcript))
            if let renumbered { onSpeakersRenumbered?(latest, renumbered) }
            status[recording.id] = nil
            transcriptSaved(for: recording)
            logger.info("Transcript saved with \(transcript.segments.count) segments")
            return true
        } catch {
            logger.error("Transcription failed: \(error.localizedDescription, privacy: .public)")
            status[recording.id] = .failed(ErrorLog.shared.record(error, area: .transcription))
            return false
        }
    }

    /// Saves the speaker names after a new transcript gave the speakers other numbers.
    var onSpeakersRenumbered: ((Recording, [Int: String]) -> Void)?

    /// The names under their new numbers, with an empty name for a number that loses its name. Nil without names.
    private func renumberedNames(of recording: Recording, for transcript: Transcript) -> [Int: String]? {
        let names = SpeakerNames.forMeeting(recording.metadata, myName: nil).numbered
        guard !names.isEmpty, let old = store.loadTranscript(for: recording) else { return nil }
        return names.mapValues { _ in "" }
            .merging(SpeakerNames.carriedOver(names, from: old, to: transcript)) { _, carried in carried }
    }

    /// Your lines that the microphone picked up from the speakers, found by comparing the loudness of
    /// both tracks (`AudioEchoDetector`). Without a Teams track, or when the audio cannot be read, the
    /// segments stay as they are.
    private func withoutAudioEcho(_ segments: [TranscriptSegment], in recording: Recording) async -> [TranscriptSegment] {
        let microphone = recording.microphoneAudioFile, teams = recording.teamsAudioFile
        guard FileManager.default.fileExists(atPath: microphone.path), FileManager.default.fileExists(atPath: teams.path),
              segments.contains(where: { $0.speaker == .me }) else { return segments }
        do {
            let result = try await Task.detached(priority: .utility) {
                AudioEchoDetector.withoutEcho(segments, microphone: try EchoEnvelopeReader.envelope(of: microphone),
                                              teams: try EchoEnvelopeReader.envelope(of: teams))
            }.value
            logger.notice("Echo removed: \(segments.count - result.count) segments")
            return result
        } catch {
            logger.error("Echo check skipped: \(error.localizedDescription, privacy: .public)")
            ErrorLog.shared.record(error, area: .transcription)
            return segments
        }
    }

    private struct AudioMissing: LocalizedError, UserMessage {
        var userMessage: String? { String(localized: "De audio van deze meeting ontbreekt of is leeg.") }
        var errorDescription: String? { userMessage }
    }

    /// False for a missing file, and for one without audio, such as from a microphone that never started.
    private static func hasAudio(_ url: URL) -> Bool {
        guard let file = try? AVAudioFile(forReading: url) else { return false }
        return file.length > 0
    }

    /// One track of a recording and where its temporary files go.
    private struct TrackContext {
        let audio: URL
        let recording: Recording
        let speaker: Speaker
        let startedAt: Date
        let workDirectory: URL

        var directory: URL { workDirectory.appendingPathComponent(speaker.rawValue) }
    }

    private struct TrackResult {
        let segments: [RawSegment]
        /// The language and model used, for the automatic choice; nil otherwise or without audio.
        let track: TrackTranscription?
    }

    /// The engines the automatic choice switches between.
    private struct AutomaticEngines {
        let parakeet: Transcriber
        let whisper: Transcriber
        let whisperModel: String
        let detector: LanguageDetector
    }

    /// Picks Parakeet or whisper for one track: from the chosen language, or by detecting it first.
    private func transcribeAutomatically(_ track: TrackContext, language: TranscriptionLanguage, engines: AutomaticEngines) async throws -> TrackResult {
        guard Self.hasAudio(track.audio) else { return TrackResult(segments: [], track: nil) }
        var plan = AutomaticEngine.plan(for: language)
        if plan == nil {
            status[track.recording.id] = .running(TranscriptionProgress(phase: .detectingLanguage, speaker: track.speaker, startedAt: track.startedAt))
            try FileManager.default.createDirectory(at: track.directory, withIntermediateDirectories: true)
            plan = AutomaticEngine.plan(detected: await engines.detector.detect(track.audio, workDirectory: track.directory))
        }
        guard let plan else { return TrackResult(segments: [], track: nil) }
        let usesParakeet = plan.engine == .parakeet
        logger.notice("Track \(track.speaker.rawValue, privacy: .public): language \(plan.languageCode, privacy: .public), \(usesParakeet ? "parakeet" : "whisper", privacy: .public)")
        let segments = try await transcribeTrack(track, with: usesParakeet ? engines.parakeet : engines.whisper, language: plan.languageCode)
        let model = usesParakeet ? LocalTranscriptionAdvisor.parakeetID : engines.whisperModel
        return TrackResult(segments: segments, track: TrackTranscription(speaker: track.speaker, language: plan.languageCode, model: model))
    }

    private func makeAutomaticEngines() throws -> AutomaticEngines {
        let downloaded = LocalWhisperModel.all.filter(models.isDownloaded).map(\.id)
        guard models.isParakeetDownloaded, LocalTranscriptionAdvisor.supportsParakeet(on: hardware),
              let id = AutomaticEngine.whisperModel(downloaded: downloaded), let model = LocalWhisperModel.named(id) else {
            throw RemoteTranscriber.Failure(message: String(localized: "Automatisch heeft Parakeet en een Whisper-model nodig. Download ze in Instellingen."))
        }
        let converter = try AudioConverter()
        return AutomaticEngines(
            parakeet: ParakeetTranscriber(),
            whisper: try WhisperCppTranscriber(model: models.file(for: model), converter: converter),
            whisperModel: id,
            detector: try LanguageDetector(model: models.file(for: model), converter: converter)
        )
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

    private func transcribeTrack(_ track: TrackContext, with transcriber: Transcriber, language: String) async throws -> [RawSegment] {
        guard Self.hasAudio(track.audio) else { return [] }
        let id = track.recording.id
        let speaker = track.speaker, startedAt = track.startedAt
        status[id] = .running(TranscriptionProgress(phase: .preparing, speaker: speaker, startedAt: startedAt))
        try FileManager.default.createDirectory(at: track.directory, withIntermediateDirectories: true)
        return try await transcriber.transcribe(track.audio, language: language, workDirectory: track.directory) { fraction in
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
                throw ModelMissing(name: "Parakeet")
            }
            return ParakeetTranscriber()
        }
        let converter = try AudioConverter()
        if choice.isLocal {
            guard let model = LocalWhisperModel.named(choice.model), models.isDownloaded(model) else {
                throw ModelMissing(name: choice.model)
            }
            return try WhisperCppTranscriber(model: models.file(for: model), converter: converter)
        }
        guard let provider = settings.provider(id: choice.source), let baseURL = URL(string: provider.baseURL) else {
            throw RemoteTranscriber.Failure(message: String(localized: "De provider van dit model bestaat niet meer. Kies een ander model."))
        }
        return RemoteTranscriber(baseURL: baseURL, model: choice.model, apiKey: settings.apiKey(for: provider.id),
                                 extraHeaders: provider.authHeaders(apiKey: settings.apiKey(for: provider.id), model: choice.model), converter: converter)
    }
}
