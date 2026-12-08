import Foundation

public enum TranscriptionLanguage: String, Codable, CaseIterable, Identifiable {
    case automatic = "auto"
    case dutch = "nl"
    case english = "en"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .automatic: String(localized: "Automatisch")
        case .dutch: String(localized: "Nederlands")
        case .english: String(localized: "Engels")
        }
    }
}

/// A whisper.cpp model that can be downloaded and run locally.
public struct LocalWhisperModel: Identifiable, Equatable {
    public let id: String
    public let description: String
    public let sizeInGB: Double

    public var fileName: String { "ggml-\(id).bin" }
    public var downloadURL: URL {
        URL(string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/\(fileName)")!
    }

    public static let all = [
        LocalWhisperModel(id: "large-v3-turbo", description: String(localized: "Snel, goed in Nederlands en Engels"), sizeInGB: 1.6),
        LocalWhisperModel(id: "large-v3", description: String(localized: "Nauwkeurigst voor Nederlands, trager"), sizeInGB: 3.1),
        LocalWhisperModel(id: "small", description: String(localized: "Snel, prima voor Engels"), sizeInGB: 0.5),
    ]

    public static func named(_ id: String) -> LocalWhisperModel? {
        all.first { $0.id == id }
    }
}

/// Configured in Settings: which models of each provider are offered for transcription, and the default.
/// Local models are offered when they are downloaded.
public struct TranscriptionSettings: Codable, Equatable {
    /// Per provider ID, the transcription models you use from it.
    public var providerModels: [String: [String]] = [:]
    /// The automatic choice when it is offered; otherwise `EngineChoices.resolve` falls back to the first available model.
    public var defaultChoice = AutomaticEngine.choice
    /// Tell the other participants apart ("Spreker 1", "Spreker 2") on Apple Silicon.
    public var detectsSpeakers = true
    /// How easily two voices count as one speaker. See `SpeakerSeparation`.
    public var speakerMergeThreshold = SpeakerSeparation.defaultThreshold

    /// Transcription models on OpenRouter, offered as suggestions; any other model ID can be added.
    public static let remoteModelSuggestions = ["openai/whisper-large-v3", "openai/gpt-4o-mini-transcribe", "openai/whisper-1"]

    /// 1 once the automatic choice was introduced. Settings without it get the automatic choice as default once,
    /// unless their default is a provider model.
    public var defaultsVersion = 1

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TranscriptionSettings()
        providerModels = try container.decodeIfPresent([String: [String]].self, forKey: .providerModels) ?? defaults.providerModels
        defaultChoice = try container.decodeIfPresent(EngineChoice.self, forKey: .defaultChoice) ?? defaults.defaultChoice
        defaultsVersion = try container.decodeIfPresent(Int.self, forKey: .defaultsVersion) ?? 0
        if defaultsVersion < 1, defaultChoice.isLocal {
            defaultChoice = AutomaticEngine.choice
        }
        defaultsVersion = defaults.defaultsVersion
        detectsSpeakers = try container.decodeIfPresent(Bool.self, forKey: .detectsSpeakers) ?? defaults.detectsSpeakers
        speakerMergeThreshold = SpeakerSeparation.clamped(
            try container.decodeIfPresent(Double.self, forKey: .speakerMergeThreshold) ?? defaults.speakerMergeThreshold
        )
    }
}
