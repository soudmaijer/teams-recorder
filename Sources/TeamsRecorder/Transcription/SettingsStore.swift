import Foundation
import TeamsRecorderCore

/// Transcription and summary settings in UserDefaults, the API keys in the Keychain.
@MainActor
final class SettingsStore: ObservableObject {
    private static let defaultsKey = "transcriptionSettings"
    private static let apiKeyAccount = "remote-transcription-api-key"
    private static let summaryDefaultsKey = "summarySettings"
    private static let summaryAPIKeyAccount = "summary-api-key"

    /// False for the demo data of the screenshots: nothing is read from or written to disk or Keychain.
    private let persistent: Bool

    @Published var transcription: TranscriptionSettings {
        didSet { save() }
    }

    @Published var remoteAPIKey: String {
        didSet { if persistent { KeychainStore.write(remoteAPIKey, for: Self.apiKeyAccount) } }
    }

    @Published var summary: SummarySettings {
        didSet { if persistent { UserDefaults.standard.set(try? JSONEncoder().encode(summary), forKey: Self.summaryDefaultsKey) } }
    }

    @Published var summaryAPIKey: String {
        didSet { if persistent { KeychainStore.write(summaryAPIKey, for: Self.summaryAPIKeyAccount) } }
    }

    init(persistent: Bool = true) {
        self.persistent = persistent
        guard persistent else {
            transcription = TranscriptionSettings()
            remoteAPIKey = ""
            summary = SummarySettings()
            summaryAPIKey = ""
            return
        }
        let data = UserDefaults.standard.data(forKey: Self.defaultsKey)
        transcription = data.flatMap { try? JSONDecoder().decode(TranscriptionSettings.self, from: $0) } ?? TranscriptionSettings()
        remoteAPIKey = KeychainStore.read(Self.apiKeyAccount) ?? ""
        let summaryData = UserDefaults.standard.data(forKey: Self.summaryDefaultsKey)
        summary = summaryData.flatMap { try? JSONDecoder().decode(SummarySettings.self, from: $0) } ?? SummarySettings()
        summaryAPIKey = KeychainStore.read(Self.summaryAPIKeyAccount) ?? ""
    }

    private func save() {
        guard persistent else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(transcription), forKey: Self.defaultsKey)
    }
}
