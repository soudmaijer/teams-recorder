import SwiftUI
import TeamsRecorderCore

/// Connections to OpenAI-compatible servers, shared by transcription and summaries.
struct ProvidersTab: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            ForEach($settings.providers) { $provider in
                Section {
                    TextField("Naam", text: $provider.name)
                    TextField("Basis-URL", text: $provider.baseURL)
                    SecureField("API-sleutel (leeg voor een lokale server)", text: Binding(
                        get: { settings.apiKey(for: provider.id) },
                        set: { settings.setAPIKey($0, for: provider.id) }
                    ))
                    Button("Verwijderen", role: .destructive) { settings.removeProvider(provider) }
                }
            }
            Section {
                Menu("Provider toevoegen") {
                    ForEach(Provider.presets, id: \.name) { preset in
                        Button(preset.name) { settings.addProvider(name: preset.name, baseURL: preset.baseURL) }
                    }
                    Divider()
                    Button("Andere (OpenAI-compatibel)") { settings.addProvider(name: "Nieuwe provider", baseURL: "https://") }
                }
                .fixedSize()
                Text("Elke server met een OpenAI-compatibele API. Welke modellen je per provider gebruikt, kies je in Transcriptie en Samenvatting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}

/// For each provider, the models you use from it for one purpose (transcription or summaries).
struct ProviderModelSections: View {
    let providers: [Provider]
    @Binding var models: [String: [String]]
    let suggestions: (Provider) -> [String]

    var body: some View {
        if providers.isEmpty {
            Section("Providers") {
                Text("Voeg een provider toe in het tabblad Providers.").foregroundStyle(.secondary)
            }
        }
        ForEach(providers) { provider in
            Section(provider.name) {
                ModelListEditor(
                    models: Binding(
                        get: { models[provider.id] ?? [] },
                        set: { models[provider.id] = $0 }
                    ),
                    suggestions: suggestions(provider)
                )
            }
        }
    }
}
