import Foundation

/// Settings as stored before providers existed: one remote endpoint for transcription,
/// and a remote endpoint plus your own server for summaries, each with their own API key.
public struct LegacySettings {
    public var transcriptionJSON: Data?
    public var summaryJSON: Data?
    public var transcriptionKey: String
    public var summaryKey: String

    public init(transcriptionJSON: Data?, summaryJSON: Data?, transcriptionKey: String, summaryKey: String) {
        self.transcriptionJSON = transcriptionJSON
        self.summaryJSON = summaryJSON
        self.transcriptionKey = transcriptionKey
        self.summaryKey = summaryKey
    }
}

public struct MigratedSettings: Equatable {
    public var providers: [Provider]
    /// Per provider ID.
    public var apiKeys: [String: String]
    public var transcription: TranscriptionSettings
    public var summary: SummarySettings
}

/// Turns the old settings into providers. Endpoints with the same URL and a compatible key become one provider.
public enum SettingsMigration {
    private struct LegacyTranscription: Decodable {
        var remoteBaseURL: String?
        var remoteModels: [String]?
        var defaultChoice: EngineChoice?
    }

    private struct LegacySummary: Decodable {
        var localBaseURL: String?
        var localModels: [String]?
        var remoteBaseURL: String?
        var remoteModels: [String]?
        var defaultChoice: EngineChoice?
        var instructions: String?
    }

    private static let openRouterURL = "https://openrouter.ai/api/v1"

    public static func migrate(_ legacy: LegacySettings) -> MigratedSettings {
        let oldTranscription = legacy.transcriptionJSON.flatMap { try? JSONDecoder().decode(LegacyTranscription.self, from: $0) }
        let oldSummary = legacy.summaryJSON.flatMap { try? JSONDecoder().decode(LegacySummary.self, from: $0) }

        var providers: [Provider] = []
        var keys: [String: String] = [:]

        /// Reuses a provider with the same URL when the keys do not conflict, otherwise adds one.
        func provider(url: String, key: String) -> String {
            if let index = providers.firstIndex(where: { $0.baseURL == url }) {
                let id = providers[index].id
                let existingKey = keys[id] ?? ""
                if existingKey.isEmpty || key.isEmpty || existingKey == key {
                    if existingKey.isEmpty && !key.isEmpty { keys[id] = key }
                    return id
                }
            }
            let name = Provider.name(for: url)
            let id = Provider.newID(for: name, existing: providers)
            let duplicateName = providers.contains { $0.name == name }
            providers.append(Provider(id: id, name: duplicateName ? "\(name) 2" : name, baseURL: url))
            if !key.isEmpty { keys[id] = key }
            return id
        }

        var transcription = TranscriptionSettings()
        let transcriptionProvider = provider(url: oldTranscription?.remoteBaseURL ?? openRouterURL, key: legacy.transcriptionKey)
        transcription.providerModels[transcriptionProvider] = oldTranscription?.remoteModels ?? TranscriptionSettings.remoteModelSuggestions
        if let old = oldTranscription?.defaultChoice {
            transcription.defaultChoice = old.source == "remote" ? EngineChoice(source: transcriptionProvider, model: old.model) : .local(old.model)
        }

        var summary = SummarySettings()
        let summaryProvider = provider(url: oldSummary?.remoteBaseURL ?? openRouterURL, key: legacy.summaryKey)
        summary.providerModels[summaryProvider] = oldSummary?.remoteModels ?? SummarySettings.remoteModelSuggestions
        summary.defaultChoice = EngineChoice(source: summaryProvider, model: SummarySettings.remoteModelSuggestions[0])

        var ownServer: String?
        if let localModels = oldSummary?.localModels, !localModels.isEmpty {
            let id = provider(url: oldSummary?.localBaseURL ?? "http://localhost:11434/v1", key: "")
            summary.providerModels[id, default: []] += localModels
            ownServer = id
        }
        if let old = oldSummary?.defaultChoice {
            switch old.source {
            case "remote": summary.defaultChoice = EngineChoice(source: summaryProvider, model: old.model)
            case "local" where oldSummary?.localModels?.contains(old.model) == true:
                summary.defaultChoice = EngineChoice(source: ownServer ?? summaryProvider, model: old.model)
            default: summary.defaultChoice = .local(old.model)
            }
        }
        if let instructions = oldSummary?.instructions { summary.instructions = instructions }

        return MigratedSettings(providers: providers, apiKeys: keys, transcription: transcription, summary: summary)
    }
}
