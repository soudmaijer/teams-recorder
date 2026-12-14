import Foundation
import TeamsRecorderCore

/// Providers, transcription and summary settings in UserDefaults, the API keys in the Keychain.
@MainActor
final class SettingsStore: ObservableObject {
    private static let providersKey = "providers"
    private static let transcriptionKey = "transcriptionSettings.v2"
    private static let summaryKey = "summarySettings.v2"

    /// False for the demo data of the screenshots: nothing is read from or written to disk or Keychain.
    private let persistent: Bool

    /// Shown instead of "Ik". The full name of the macOS account until you change it.
    @Published var myName: String = UserDefaults.standard.string(forKey: "myName") ?? NSFullUserName() {
        didSet { if persistent { UserDefaults.standard.set(myName, forKey: "myName") } }
    }

    @Published var providers: [Provider] {
        didSet { store(providers, Self.providersKey) }
    }

    /// Per provider ID.
    @Published private(set) var apiKeys: [String: String]

    @Published var transcription: TranscriptionSettings {
        didSet { store(transcription, Self.transcriptionKey) }
    }

    @Published var summary: SummarySettings {
        didSet { store(summary, Self.summaryKey) }
    }

    init(persistent: Bool = true) {
        self.persistent = persistent
        let defaults = UserDefaults.standard
        if persistent, let data = defaults.data(forKey: Self.providersKey),
           let providers = try? JSONDecoder().decode([Provider].self, from: data) {
            self.providers = providers
            // Keys saved before spaces and line breaks were removed lose them here.
            apiKeys = Dictionary(uniqueKeysWithValues: providers.map { ($0.id, ProviderInput.cleaned(KeychainStore.read(Self.account($0.id)) ?? "")) })
            transcription = Self.load(TranscriptionSettings.self, Self.transcriptionKey) ?? TranscriptionSettings()
            summary = Self.load(SummarySettings.self, Self.summaryKey) ?? SummarySettings()
            return
        }

        // First start with providers: take over the settings and keys of earlier versions.
        let legacy = persistent
            ? LegacySettings(
                transcriptionJSON: defaults.data(forKey: "transcriptionSettings"),
                summaryJSON: defaults.data(forKey: "summarySettings"),
                transcriptionKey: KeychainStore.read("remote-transcription-api-key") ?? "",
                summaryKey: KeychainStore.read("summary-api-key") ?? ""
            )
            : LegacySettings(transcriptionJSON: nil, summaryJSON: nil, transcriptionKey: "", summaryKey: "")
        let migrated = SettingsMigration.migrate(legacy)
        providers = migrated.providers
        apiKeys = migrated.apiKeys
        transcription = migrated.transcription
        summary = migrated.summary
        guard persistent else { return }
        for (id, key) in migrated.apiKeys { KeychainStore.write(key, for: Self.account(id)) }
        store(providers, Self.providersKey)
        store(transcription, Self.transcriptionKey)
        store(summary, Self.summaryKey)
    }

    func provider(id: String) -> Provider? {
        providers.first { $0.id == id }
    }

    func apiKey(for providerID: String) -> String {
        apiKeys[providerID] ?? ""
    }

    func setAPIKey(_ key: String, for providerID: String) {
        let key = ProviderInput.cleaned(key)
        apiKeys[providerID] = key
        if persistent { KeychainStore.write(key, for: Self.account(providerID)) }
    }

    func addProvider(name: String, baseURL: String) {
        let id = Provider.newID(for: name, existing: providers)
        providers.append(Provider(id: id, name: name, baseURL: baseURL, api: ProviderAPI.forPreset(baseURL: baseURL)))
        if baseURL == Provider.presets.first?.baseURL {
            transcription.providerModels[id] = TranscriptionSettings.remoteModelSuggestions
            summary.providerModels[id] = SummarySettings.remoteModelSuggestions
        }
    }

    func removeProvider(_ provider: Provider) {
        providers.removeAll { $0.id == provider.id }
        transcription.providerModels[provider.id] = nil
        summary.providerModels[provider.id] = nil
        setAPIKey("", for: provider.id)
    }

    private static func account(_ providerID: String) -> String { "provider-\(providerID)" }

    private static func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }

    private func store<T: Encodable>(_ value: T, _ key: String) {
        guard persistent else { return }
        UserDefaults.standard.set(try? JSONEncoder().encode(value), forKey: key)
    }
}
