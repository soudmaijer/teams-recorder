import Foundation
import TeamsRecorderCore

/// Transcription and summary settings in UserDefaults, the API keys in the Keychain.
@MainActor
final class SettingsStore: ObservableObject {
    private static let defaultsKey = "transcriptionSettings"
    private static let apiKeyAccount = "remote-transcription-api-key"
    private static let summaryDefaultsKey = "summarySettings"
    private static let summaryAPIKeyAccount = "summary-api-key"

    @Published var transcription: TranscriptionSettings {
        didSet { save() }
    }

    @Published var remoteAPIKey: String {
        didSet { KeychainStore.write(remoteAPIKey, for: Self.apiKeyAccount) }
    }

    @Published var summary: SummarySettings {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(summary), forKey: Self.summaryDefaultsKey) }
    }

    @Published var summaryAPIKey: String {
        didSet { KeychainStore.write(summaryAPIKey, for: Self.summaryAPIKeyAccount) }
    }

    init() {
        let data = UserDefaults.standard.data(forKey: Self.defaultsKey)
        transcription = data.flatMap { try? JSONDecoder().decode(TranscriptionSettings.self, from: $0) } ?? TranscriptionSettings()
        remoteAPIKey = KeychainStore.read(Self.apiKeyAccount) ?? ""
        let summaryData = UserDefaults.standard.data(forKey: Self.summaryDefaultsKey)
        summary = summaryData.flatMap { try? JSONDecoder().decode(SummarySettings.self, from: $0) } ?? SummarySettings()
        summaryAPIKey = KeychainStore.read(Self.summaryAPIKeyAccount) ?? ""
    }

    private func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(transcription), forKey: Self.defaultsKey)
    }
}
