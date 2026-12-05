import Foundation

public enum TranscriptionLanguage: String, Codable, CaseIterable, Identifiable {
    case automatic = "auto"
    case dutch = "nl"
    case english = "en"

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .automatic: "Automatisch"
        case .dutch: "Nederlands"
        case .english: "Engels"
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
        LocalWhisperModel(id: "large-v3-turbo", description: "Snel, goed in Nederlands en Engels", sizeInGB: 1.6),
        LocalWhisperModel(id: "large-v3", description: "Nauwkeurigst voor Nederlands, trager", sizeInGB: 3.1),
        LocalWhisperModel(id: "small", description: "Snel, prima voor Engels", sizeInGB: 0.5),
    ]

    public static func named(_ id: String) -> LocalWhisperModel? {
        all.first { $0.id == id }
    }
}

/// Configured in Settings: the remote endpoint, which remote models are offered, and the default.
/// Local models are offered when they are downloaded.
public struct TranscriptionSettings: Codable, Equatable {
    public var remoteBaseURL = "https://openrouter.ai/api/v1"
    public var remoteModels = TranscriptionSettings.remoteModelSuggestions
    public var defaultChoice = EngineChoice(provider: .local, model: LocalWhisperModel.all[0].id)

    /// Transcription models on OpenRouter, offered as suggestions; any other model ID can be added.
    public static let remoteModelSuggestions = ["openai/whisper-large-v3", "openai/gpt-4o-mini-transcribe", "openai/whisper-1"]

    public init() {}

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = TranscriptionSettings()
        remoteBaseURL = try container.decodeIfPresent(String.self, forKey: .remoteBaseURL) ?? defaults.remoteBaseURL
        remoteModels = try container.decodeIfPresent([String].self, forKey: .remoteModels) ?? defaults.remoteModels
        defaultChoice = try container.decodeIfPresent(EngineChoice.self, forKey: .defaultChoice) ?? defaults.defaultChoice
    }
}
