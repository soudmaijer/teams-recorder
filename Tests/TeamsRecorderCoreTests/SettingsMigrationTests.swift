import Foundation
import Testing
@testable import TeamsRecorderCore

struct SettingsMigrationTests {
    private func json(_ text: String) -> Data { Data(text.utf8) }

    @Test func freshInstallGetsOpenRouterWithSuggestions() {
        let result = SettingsMigration.migrate(LegacySettings(transcriptionJSON: nil, summaryJSON: nil, transcriptionKey: "", summaryKey: ""))
        #expect(result.providers.map(\.id) == ["openrouter"])
        #expect(result.apiKeys.isEmpty)
        #expect(result.transcription.providerModels["openrouter"] == TranscriptionSettings.remoteModelSuggestions)
        #expect(result.summary.providerModels["openrouter"] == SummarySettings.remoteModelSuggestions)
        #expect(result.summary.defaultChoice == SummarySettings().defaultChoice)
    }

    @Test func sameURLAndKeyBecomeOneProvider() {
        let result = SettingsMigration.migrate(LegacySettings(
            transcriptionJSON: json(#"{"remoteBaseURL":"https://openrouter.ai/api/v1","remoteModels":["openai/whisper-1"],"defaultChoice":{"provider":"remote","model":"openai/whisper-1"}}"#),
            summaryJSON: json(#"{"remoteBaseURL":"https://openrouter.ai/api/v1","remoteModels":["x/y"],"defaultChoice":{"provider":"remote","model":"x/y"}}"#),
            transcriptionKey: "key", summaryKey: "key"
        ))
        #expect(result.providers.count == 1)
        #expect(result.apiKeys == ["openrouter": "key"])
        #expect(result.transcription.providerModels == ["openrouter": ["openai/whisper-1"]])
        #expect(result.transcription.defaultChoice == EngineChoice(source: "openrouter", model: "openai/whisper-1"))
        #expect(result.summary.defaultChoice == EngineChoice(source: "openrouter", model: "x/y"))
    }

    @Test func oneMissingKeyStillMerges() {
        let result = SettingsMigration.migrate(LegacySettings(transcriptionJSON: nil, summaryJSON: nil, transcriptionKey: "", summaryKey: "key"))
        #expect(result.providers.count == 1)
        #expect(result.apiKeys == ["openrouter": "key"])
    }

    @Test func differentKeysBecomeTwoProviders() {
        let result = SettingsMigration.migrate(LegacySettings(transcriptionJSON: nil, summaryJSON: nil, transcriptionKey: "a", summaryKey: "b"))
        #expect(result.providers.map(\.id) == ["openrouter", "openrouter-2"])
        #expect(result.providers.map(\.name) == ["OpenRouter", "OpenRouter 2"])
        #expect(result.apiKeys == ["openrouter": "a", "openrouter-2": "b"])
        #expect(result.summary.providerModels.keys.contains("openrouter-2"))
    }

    @Test func ownServerWithModelsBecomesProvider() {
        let result = SettingsMigration.migrate(LegacySettings(
            transcriptionJSON: nil,
            summaryJSON: json(#"{"localBaseURL":"http://localhost:1234/v1","localModels":["qwen"],"defaultChoice":{"provider":"local","model":"qwen"},"instructions":"Kort."}"#),
            transcriptionKey: "", summaryKey: ""
        ))
        #expect(result.providers.map(\.name) == ["OpenRouter", "LM Studio"])
        #expect(result.summary.providerModels["lm-studio"] == ["qwen"])
        #expect(result.summary.defaultChoice == EngineChoice(source: "lm-studio", model: "qwen"))
        #expect(result.summary.instructions == "Kort.")
    }

    @Test func keepsLocalDefaults() {
        let result = SettingsMigration.migrate(LegacySettings(
            transcriptionJSON: json(#"{"defaultChoice":{"provider":"local","model":"small"}}"#),
            summaryJSON: json(#"{"defaultChoice":{"provider":"local","model":"qwen3.5-9b"}}"#),
            transcriptionKey: "", summaryKey: ""
        ))
        #expect(result.transcription.defaultChoice == .local("small"))
        #expect(result.summary.defaultChoice == .local("qwen3.5-9b"))
    }
}
