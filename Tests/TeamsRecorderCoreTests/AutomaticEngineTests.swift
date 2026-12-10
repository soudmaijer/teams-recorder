import Foundation
import Testing
@testable import TeamsRecorderCore

struct AutomaticEngineTests {
    // MARK: Choosing the window

    private let loud: Float = 0.1
    private let quiet: Float = 0.001

    private func blocks(_ pattern: [(Float, Int)]) -> [Float] {
        pattern.flatMap { Array(repeating: $0.0, count: $0.1) }
    }

    @Test func picksTheWindowWithTheMostSpeech() {
        // 1 s blocks: 20 s silence, a 3 s greeting, 30 s silence, then 60 s of conversation.
        let loudness = blocks([(quiet, 20), (loud, 3), (quiet, 30), (loud, 60)])
        #expect(SpeechWindow.densest(blockLoudness: loudness, blockSeconds: 1) == 53...83)
    }

    @Test func picksTheEarliestOfEqualWindows() {
        let loudness = blocks([(quiet, 10), (loud, 40), (quiet, 10), (loud, 40)])
        #expect(SpeechWindow.densest(blockLoudness: loudness, blockSeconds: 1) == 10...40)
    }

    @Test func usesTheWholeTrackWhenItIsShorterThanTheWindow() {
        let loudness = blocks([(quiet, 2), (loud, 8)])
        #expect(SpeechWindow.densest(blockLoudness: loudness, blockSeconds: 1) == 0...10)
    }

    @Test func worksWhenTheTrackIsExactlyOneWindow() {
        #expect(SpeechWindow.densest(blockLoudness: blocks([(loud, 30)]), blockSeconds: 1) == 0...30)
    }

    @Test func rejectsTooLittleSpeech() {
        let loudness = blocks([(quiet, 50), (loud, 4), (quiet, 50)])
        #expect(SpeechWindow.densest(blockLoudness: loudness, blockSeconds: 1) == nil)
        #expect(SpeechWindow.densest(blockLoudness: blocks([(loud, 5)]), blockSeconds: 1) == 0...5)
    }

    @Test func rejectsSilentEmptyAndInvalidInput() {
        #expect(SpeechWindow.densest(blockLoudness: blocks([(quiet, 100)]), blockSeconds: 1) == nil)
        #expect(SpeechWindow.densest(blockLoudness: [], blockSeconds: 1) == nil)
        #expect(SpeechWindow.densest(blockLoudness: blocks([(loud, 10)]), blockSeconds: 0) == nil)
    }

    @Test func countsSoundWithTheSilenceTrimThreshold() {
        let justBelow = pow(10, SilenceTrim.soundThresholdDecibels / 20) * 0.99
        #expect(SpeechWindow.densest(blockLoudness: Array(repeating: justBelow, count: 100), blockSeconds: 1) == nil)
    }

    // MARK: Parsing whisper-cli

    @Test func parsesTheDetectedLanguage() {
        let output = """
            main: processing 'detect.wav' (104213 samples, 6.5 sec), 4 threads, 1 processors, 5 beams + best of 5, lang = auto
            whisper_full_with_state: auto-detected language: nl (p = 0.998946)
            whisper_print_timings:    total time =  1092.44 ms
            """
        #expect(WhisperLanguageDetection.parse(output) == DetectedLanguage(code: "nl", probability: 0.998946))
    }

    @Test func takesTheLastOfSeveralDetections() {
        let output = "auto-detected language: en (p = 0.4)\nauto-detected language: de (p = 0.91)\n"
        #expect(WhisperLanguageDetection.parse(output) == DetectedLanguage(code: "de", probability: 0.91))
    }

    @Test func rejectsOutputWithoutADetection() {
        #expect(WhisperLanguageDetection.parse("") == nil)
        #expect(WhisperLanguageDetection.parse("whisper_print_timings: total time = 948.10 ms\nggml_metal_free: deallocating") == nil)
    }

    @Test func rejectsMalformedDetections() {
        #expect(WhisperLanguageDetection.parse("auto-detected language: nl") == nil)
        #expect(WhisperLanguageDetection.parse("auto-detected language: nl (p = )") == nil)
        #expect(WhisperLanguageDetection.parse("auto-detected language: NL (p = 0.9)") == nil)
        #expect(WhisperLanguageDetection.parse("auto-detected language: nl (p = 1.5)") == nil)
        #expect(WhisperLanguageDetection.parse("auto-detected language: nl (p = 0.9") == nil)
    }

    @Test func buildsTheDetectionArguments() {
        let arguments = WhisperLanguageDetection.arguments(model: "/m.bin", wav: "/a.wav", window: 53.25...83.25)
        #expect(arguments == ["-m", "/m.bin", "-f", "/a.wav", "-dl", "-ot", "53250", "-d", "30000"])
        #expect(!arguments.contains("-np"))
    }

    // MARK: Engine decision

    @Test func chosenLanguageDecidesWithoutDetection() {
        #expect(AutomaticEngine.plan(for: .english) == TrackPlan(engine: .parakeet, languageCode: "en"))
        #expect(AutomaticEngine.plan(for: .dutch) == TrackPlan(engine: .whisper, languageCode: "nl"))
        #expect(AutomaticEngine.plan(for: .automatic) == nil)
    }

    @Test func confidentEnglishGoesToParakeet() {
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "en", probability: 0.70)) == TrackPlan(engine: .parakeet, languageCode: "en"))
    }

    @Test func confidentOtherLanguageGoesToWhisperWithThatLanguage() {
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "nl", probability: 0.70)) == TrackPlan(engine: .whisper, languageCode: "nl"))
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "de", probability: 0.95)) == TrackPlan(engine: .whisper, languageCode: "de"))
    }

    @Test func unsureDetectionFallsBackToWhisperAuto() {
        let fallback = TrackPlan(engine: .whisper, languageCode: "auto")
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "en", probability: 0.69)) == fallback)
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "nl", probability: 0.69)) == fallback)
    }

    @Test func noDetectionFallsBackToWhisperAuto() {
        #expect(AutomaticEngine.plan(detected: nil) == TrackPlan(engine: .whisper, languageCode: "auto"))
    }

    @Test func untrustedLanguageFallsBackToWhisperAuto() {
        // A confident but unlikely detection (e.g. Afrikaans on a Dutch speaker) must not be forced on whisper.
        let fallback = TrackPlan(engine: .whisper, languageCode: "auto")
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "af", probability: 0.99)) == fallback)
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "cy", probability: 0.99)) == fallback)
        // A trusted language is still forced.
        #expect(AutomaticEngine.plan(detected: DetectedLanguage(code: "fr", probability: 0.99)) == TrackPlan(engine: .whisper, languageCode: "fr"))
    }

    // MARK: Choices and default

    @Test func offersAutomaticFirstWhenBothEnginesArePresent() {
        #expect(AutomaticEngine.localChoices(parakeet: true, whisperModels: ["large-v3-turbo", "small"])
            == ["auto", "parakeet-v3", "large-v3-turbo", "small"])
    }

    @Test func offersNoAutomaticWithoutParakeetOrWhisper() {
        #expect(AutomaticEngine.localChoices(parakeet: false, whisperModels: ["small"]) == ["small"])
        #expect(AutomaticEngine.localChoices(parakeet: true, whisperModels: []) == ["parakeet-v3"])
        #expect(AutomaticEngine.localChoices(parakeet: false, whisperModels: []) == [])
    }

    @Test func automaticUsesTheBestDownloadedWhisperModel() {
        #expect(AutomaticEngine.whisperModel(downloaded: ["small", "large-v3-turbo"]) == "large-v3-turbo")
        #expect(AutomaticEngine.whisperModel(downloaded: ["small"]) == "small")
        #expect(AutomaticEngine.whisperModel(downloaded: ["unknown"]) == nil)
    }

    @Test func defaultIsAutomaticWhenOffered() {
        let groups = EngineChoices.grouped(local: AutomaticEngine.localChoices(parakeet: true, whisperModels: ["large-v3-turbo"]), providers: [])
        #expect(EngineChoices.resolve(TranscriptionSettings().defaultChoice, in: groups) == AutomaticEngine.choice)
    }

    @Test func defaultFallsBackToTheAvailableEngine() {
        let onlyWhisper = EngineChoices.grouped(local: AutomaticEngine.localChoices(parakeet: false, whisperModels: ["large-v3-turbo", "small"]), providers: [])
        #expect(EngineChoices.resolve(TranscriptionSettings().defaultChoice, in: onlyWhisper) == .local("large-v3-turbo"))
        let onlyParakeet = EngineChoices.grouped(local: AutomaticEngine.localChoices(parakeet: true, whisperModels: []), providers: [])
        #expect(EngineChoices.resolve(TranscriptionSettings().defaultChoice, in: onlyParakeet) == .local("parakeet-v3"))
        #expect(EngineChoices.resolve(TranscriptionSettings().defaultChoice, in: []) == nil)
    }

    @Test func oldSettingsWithALocalDefaultSwitchToAutomaticOnce() throws {
        let old = #"{"defaultChoice":{"source":"local","model":"large-v3-turbo"}}"#
        let settings = try JSONDecoder().decode(TranscriptionSettings.self, from: Data(old.utf8))
        #expect(settings.defaultChoice == AutomaticEngine.choice)

        var chosen = settings
        chosen.defaultChoice = .local("small")
        let reloaded = try JSONDecoder().decode(TranscriptionSettings.self, from: JSONEncoder().encode(chosen))
        #expect(reloaded.defaultChoice == .local("small"))
    }

    @Test func oldSettingsWithAProviderDefaultKeepIt() throws {
        let old = #"{"defaultChoice":{"source":"openrouter","model":"openai/whisper-1"}}"#
        let settings = try JSONDecoder().decode(TranscriptionSettings.self, from: Data(old.utf8))
        #expect(settings.defaultChoice == EngineChoice(source: "openrouter", model: "openai/whisper-1"))
    }

    @Test func showsTheAutomaticTitleInPickers() {
        #expect(AutomaticEngine.isAutomatic(.local("auto")))
        #expect(!AutomaticEngine.isAutomatic(EngineChoice(source: "openrouter", model: "auto")))
        #expect(AutomaticEngine.title == "Automatisch: Parakeet voor Engels, Whisper voor andere talen")
    }

    // MARK: Stored metadata

    private let tracks = [
        TrackTranscription(speaker: .others, language: "en", model: "parakeet-v3"),
        TrackTranscription(speaker: .me, language: "nl", model: "large-v3-turbo"),
    ]

    @Test func labelsTheEngineWithTheModelsUsed() {
        #expect(AutomaticEngine.label(tracks: tracks, whisperModel: "large-v3-turbo") == "Lokaal: parakeet-v3 + large-v3-turbo")
        #expect(AutomaticEngine.label(tracks: [tracks[1], tracks[1]], whisperModel: "large-v3-turbo") == "Lokaal: large-v3-turbo")
        #expect(AutomaticEngine.label(tracks: [], whisperModel: "small") == "Lokaal: small")
    }

    @Test func listsTheDetectedLanguagesOnce() {
        let nl = Locale(identifier: "nl")
        #expect(TrackTranscription.languages(tracks, locale: nl) == ["Engels", "Nederlands"])
        let same = [TrackTranscription(speaker: .others, language: "nl", model: "large-v3"), TrackTranscription(speaker: .me, language: "nl", model: "large-v3")]
        #expect(TrackTranscription.languages(same, locale: nl) == ["Nederlands"])
        #expect(TrackTranscription.languages([TrackTranscription(speaker: .me, language: "auto", model: "small")], locale: nl).isEmpty)
    }

    @Test func storesTracksWithTheTranscript() throws {
        let transcript = Transcript(segments: [], engine: "Lokaal: parakeet-v3 + large-v3-turbo", language: "auto", createdAt: Date(timeIntervalSince1970: 0), tracks: tracks)
        let decoded = try JSONDecoder().decode(Transcript.self, from: JSONEncoder().encode(transcript))
        #expect(decoded == transcript)
        #expect(decoded.tracks == tracks)
    }

    @Test func loadsTranscriptsWithoutTracks() throws {
        let old = #"{"segments":[{"speaker":"me","start":0,"end":1,"text":"Hoi"}],"engine":"Lokaal: small","language":"nl","createdAt":0}"#
        let transcript = try JSONDecoder().decode(Transcript.self, from: Data(old.utf8))
        #expect(transcript.tracks == nil)
        #expect(transcript.engine == "Lokaal: small")
        #expect(transcript.segments.count == 1)
    }

    @Test func showsLanguageDetectionInProgress() {
        let progress = TranscriptionProgress(phase: .detectingLanguage, speaker: .others, startedAt: Date(timeIntervalSince1970: 0))
        #expect(progress.text(at: Date(timeIntervalSince1970: 5)).contains("Taal herkennen…"))
        #expect(progress.fraction == nil)
    }
}
