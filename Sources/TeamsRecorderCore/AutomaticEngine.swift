import Foundation

/// The engine choice "Automatisch": Parakeet for English, whisper for other languages.
///
/// Parakeet v3 is good in English but weaker in Dutch; whisper large-v3-turbo is better in Dutch.
/// With a chosen language the engine follows from it. With language Automatisch each track gets a
/// short language detection by whisper first.
public enum AutomaticEngine {
    /// The model ID of the automatic choice in an `EngineChoice`.
    public static let modelID = "auto"
    /// Below this detection probability the language counts as unknown.
    public static let minimumProbability = 0.7
    /// Languages we let whisper be forced to. A detected code outside this set, even above the
    /// threshold, falls back to whisper "auto": a wrong detection then cannot force a bad language.
    static let trustedWhisperLanguages: Set<String> = ["nl", "en", "de", "fr", "es", "it", "pt", "da", "sv", "no"]

    public static var choice: EngineChoice { .local(modelID) }

    public static func isAutomatic(_ choice: EngineChoice) -> Bool {
        choice == Self.choice
    }

    /// Shown in pickers instead of the model ID.
    public static var title: String { String(localized: "Automatisch: Parakeet voor Engels, Whisper voor andere talen") }

    /// The whisper model the automatic choice uses: the first downloaded model in the order of `LocalWhisperModel.all`.
    public static func whisperModel(downloaded: [String]) -> String? {
        LocalWhisperModel.all.map(\.id).first(where: downloaded.contains)
    }

    /// The local models offered in a picker: the automatic choice first when both Parakeet and a whisper model are present.
    public static func localChoices(parakeet: Bool, whisperModels: [String]) -> [String] {
        let both = parakeet && whisperModel(downloaded: whisperModels) != nil
        return (both ? [modelID] : []) + (parakeet ? [LocalTranscriptionAdvisor.parakeetID] : []) + whisperModels
    }

    /// The engine label stored with a transcript: "Lokaal: parakeet-v3 + large-v3-turbo", the models in the order used.
    /// Without any track (no audio) it names `whisperModel`.
    public static func label(tracks: [TrackTranscription], whisperModel: String) -> String {
        let models = tracks.map(\.model).uniqued()
        return EngineChoices.label(for: .local(models.isEmpty ? whisperModel : models.joined(separator: " + ")), providers: [])
    }

    /// The plan for a track when the language is chosen, or nil when it has to be detected first.
    public static func plan(for language: TranscriptionLanguage) -> TrackPlan? {
        switch language {
        case .automatic: nil
        case .english: TrackPlan(engine: .parakeet, languageCode: TranscriptionLanguage.english.rawValue)
        case .dutch: TrackPlan(engine: .whisper, languageCode: TranscriptionLanguage.dutch.rawValue)
        }
    }

    /// The plan for a track after detection. A low probability, a failed detection, or a language we do
    /// not trust falls back to whisper "auto", which lets whisper decide the language per segment.
    public static func plan(detected: DetectedLanguage?) -> TrackPlan {
        guard let detected, detected.probability >= minimumProbability else {
            return TrackPlan(engine: .whisper, languageCode: TranscriptionLanguage.automatic.rawValue)
        }
        if detected.code == TranscriptionLanguage.english.rawValue {
            return TrackPlan(engine: .parakeet, languageCode: detected.code)
        }
        guard trustedWhisperLanguages.contains(detected.code) else {
            return TrackPlan(engine: .whisper, languageCode: TranscriptionLanguage.automatic.rawValue)
        }
        return TrackPlan(engine: .whisper, languageCode: detected.code)
    }
}

/// Which engine transcribes one track and in which language.
public struct TrackPlan: Equatable, Sendable {
    public enum Engine: Equatable, Sendable {
        case parakeet
        case whisper
    }

    public let engine: Engine
    /// A whisper language code such as "nl", or "auto" when the language is unknown.
    public let languageCode: String

    public init(engine: Engine, languageCode: String) {
        self.engine = engine
        self.languageCode = languageCode
    }
}

/// A language whisper detected, with its probability from 0 to 1.
public struct DetectedLanguage: Equatable, Sendable {
    public let code: String
    public let probability: Double

    public init(code: String, probability: Double) {
        self.code = code
        self.probability = probability
    }
}

public enum WhisperLanguageDetection {
    /// The audio whisper listens to for detection.
    public static let windowSeconds: Double = 30

    /// whisper-cli with `-dl` writes "whisper_full_with_state: auto-detected language: nl (p = 0.998946)" to stderr.
    /// Nil when the output has no such line, or the line is malformed. With several lines the last one counts.
    public static func parse(_ output: String) -> DetectedLanguage? {
        let pattern = #/auto-detected language: ([a-z]+) \(p = ([0-9]*\.?[0-9]+)\)/#
        guard let match = output.matches(of: pattern).last,
              let probability = Double(match.output.2),
              (0...1).contains(probability) else { return nil }
        return DetectedLanguage(code: String(match.output.1), probability: probability)
    }

    /// The arguments for whisper-cli that detect the language of `window` in `wav` and stop.
    /// Without `-np`: that flag also hides the "auto-detected language" line.
    public static func arguments(model: String, wav: String, window: ClosedRange<Double>) -> [String] {
        let offset = Int((window.lowerBound * 1000).rounded())
        let duration = Int(((window.upperBound - window.lowerBound) * 1000).rounded())
        return ["-m", model, "-f", wav, "-dl", "-ot", String(offset), "-d", String(duration)]
    }
}

/// Picks the part of a track that is best for language detection.
public enum SpeechWindow {
    /// Less sound than this in the best window is too little to detect a language from.
    public static let minimumSpeechSeconds: Double = 5

    /// The window of `windowSeconds` with the most sound, the earliest one when several are equal.
    /// Leading silence and a short greeting lose to a stretch of real conversation.
    /// Nil when even the best window has less than `minimumSpeechSeconds` of sound.
    /// - Parameter blockLoudness: RMS loudness of consecutive blocks, as for `SilenceTrim`.
    public static func densest(
        blockLoudness: [Float], blockSeconds: Double, windowSeconds: Double = WhisperLanguageDetection.windowSeconds
    ) -> ClosedRange<Double>? {
        guard blockSeconds > 0, !blockLoudness.isEmpty else { return nil }
        let threshold = pow(10, SilenceTrim.soundThresholdDecibels / 20)
        let sound = blockLoudness.map { $0 > threshold ? 1 : 0 }
        let width = min(sound.count, max(1, Int((windowSeconds / blockSeconds).rounded())))

        var count = sound[0..<width].reduce(0, +)
        var best = (start: 0, count: count)
        for start in stride(from: 1, through: sound.count - width, by: 1) {
            count += sound[start + width - 1] - sound[start - 1]
            if count > best.count { best = (start, count) }
        }
        guard Double(best.count) * blockSeconds >= minimumSpeechSeconds else { return nil }
        return Double(best.start) * blockSeconds...Double(best.start + width) * blockSeconds
    }
}

/// Which language and model transcribed one track, stored with the transcript.
public struct TrackTranscription: Codable, Equatable {
    public var speaker: Speaker
    /// A whisper language code such as "nl", or "auto" when it was not known.
    public var language: String
    /// The model ID, for example "parakeet-v3" or "large-v3-turbo".
    public var model: String

    public init(speaker: Speaker, language: String, model: String) {
        self.speaker = speaker
        self.language = language
        self.model = model
    }

    /// "Engels · parakeet-v3", the language in the language of `locale`.
    public func label(locale: Locale = .current) -> String {
        let name = language == TranscriptionLanguage.automatic.rawValue
            ? String(localized: "taal onbekend")
            : locale.localizedString(forLanguageCode: language) ?? language
        return "\(name) · \(model)"
    }

    /// "Anderen: Engels · parakeet-v3, Ik: Nederlands · large-v3-turbo".
    public static func line(_ tracks: [TrackTranscription], locale: Locale = .current) -> String {
        tracks.map { "\($0.speaker.label): \($0.label(locale: locale))" }.joined(separator: ", ")
    }
}
