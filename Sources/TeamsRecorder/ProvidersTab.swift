import SwiftUI
import TeamsRecorderCore

/// Connections to OpenAI-compatible servers, shared by transcription and summaries.
struct ProvidersTab: View {
    @ObservedObject var settings: SettingsStore

    var body: some View {
        Form {
            Section("Lokaal (ingebouwd)") {
                Text("Parakeet, Whisper en de llama.cpp-modellen draaien in de app zelf. Je hoeft er geen provider voor toe te voegen. Download ze in Transcriptie en Samenvatting.")
                    .foregroundStyle(.secondary)
            }
            ForEach($settings.providers) { $provider in
                Section(provider.name) {
                    LabeledContent("Naam") {
                        TextField("Naam", text: $provider.name, prompt: Text("Bijvoorbeeld: OpenRouter"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                    }
                    LabeledContent("Basis-URL") {
                        TextField("Basis-URL", text: Binding(
                            get: { provider.baseURL },
                            set: {
                                provider.baseURL = ProviderInput.cleaned($0)
                                // A URL that names the API sets it, so "…/anthropic" needs no second step.
                                if let api = ProviderAPI.detected(baseURL: provider.baseURL) { provider.api = api }
                            }
                        ), prompt: Text(verbatim: "https://openrouter.ai/api/v1"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .font(.body.monospaced())
                    }
                    Picker("API", selection: Binding(
                        get: { provider.kind },
                        set: { provider.api = $0 }
                    )) {
                        Text("OpenAI-compatibel (chat/completions)").tag(ProviderAPI.chatCompletions)
                        Text("Anthropic Messages (v1/messages)").tag(ProviderAPI.anthropicMessages)
                    }
                    APIKeyField(key: Binding(
                        get: { settings.apiKey(for: provider.id) },
                        set: { settings.setAPIKey($0, for: provider.id) }
                    ))
                    LabeledContent {
                        TextField("Sleutel ook sturen in header", text: Binding(
                            get: { provider.keyHeader ?? "" },
                            set: { provider.keyHeader = ProviderInput.cleaned($0).isEmpty ? nil : ProviderInput.cleaned($0) }
                        ), prompt: Text("Bijvoorbeeld: api-key"))
                            .labelsHidden()
                            .textFieldStyle(.roundedBorder)
                            .multilineTextAlignment(.leading)
                            .font(.body.monospaced())
                    } label: {
                        Text("Sleutel ook sturen in header")
                        Text("Alleen als je gateway daarom vraagt. Vul de naam van de header in, niet de sleutel.")
                    }
                    SentHeadersView(headers: provider.authHeaders(apiKey: settings.apiKey(for: provider.id)))
                    HStack {
                        ProviderCheckButton(provider: provider, apiKey: settings.apiKey(for: provider.id),
                                            model: settings.summary.providerModels[provider.id]?.first)
                        Spacer()
                        Button("Verwijderen", role: .destructive) { settings.removeProvider(provider) }
                    }
                }
            }
            Section("Nieuwe provider") {
                Menu("Toevoegen…") {
                    Section("Cloud") {
                        ForEach(Provider.cloudPresets, id: \.name) { preset in
                            Button(preset.name) { settings.addProvider(name: preset.name, baseURL: preset.baseURL) }
                        }
                    }
                    Section("Eigen server (op je Mac of netwerk)") {
                        ForEach(Provider.ownServerPresets, id: \.name) { preset in
                            Button(preset.name) { settings.addProvider(name: preset.name, baseURL: preset.baseURL) }
                        }
                    }
                    Divider()
                    Button("Andere (OpenAI-compatibel)") { settings.addProvider(name: String(localized: "Nieuwe provider"), baseURL: "https://") }
                }
                .fixedSize()
                Text("Een externe server met een OpenAI-compatibele API. Welke modellen je per provider gebruikt, kies je in Transcriptie en Samenvatting.")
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

/// "Verbinding testen": one request that checks the address and the key, with the result next to it.
private struct ProviderCheckButton: View {
    let provider: Provider
    let apiKey: String
    /// For Anthropic: the model the test asks one token from.
    let model: String?
    @StateObject private var state = ProviderCheckState()

    var body: some View {
        HStack(spacing: 8) {
            Button("Verbinding testen") { Task { await state.check(provider: provider, apiKey: apiKey, model: model) } }
                .disabled(state.isChecking)
            if state.isChecking {
                ProgressView().controlSize(.small)
            } else if let outcome = state.outcome {
                Label(outcome.message, systemImage: outcome.isSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(outcome.isSuccess ? .green : .red)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // A changed address or key makes the old result meaningless.
        .onChange(of: provider) { _, _ in state.outcome = nil }
        .onChange(of: apiKey) { _, _ in state.outcome = nil }
    }
}

@MainActor
final class ProviderCheckState: ObservableObject {
    @Published var outcome: ProviderCheck.Outcome?
    @Published private(set) var isChecking = false

    func check(provider: Provider, apiKey: String, model: String?) async {
        guard let request = ProviderCheck.request(for: provider, apiKey: apiKey, model: provider.kind == .anthropicMessages ? model : nil) else {
            outcome = .invalidURL
            return
        }
        isChecking = true
        defer { isChecking = false }
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            outcome = ProviderCheck.outcome(status: (response as? HTTPURLResponse)?.statusCode ?? 0, body: data, api: provider.kind)
        } catch {
            outcome = .unreachable(error.localizedDescription)
        }
    }
}

/// The API key: hidden, or shown on request, with a summary below it so you can see which key it is
/// and that it is complete. Spaces and line breaks are removed as you type or paste.
private struct APIKeyField: View {
    @Binding var key: String
    @StateObject private var visibility = SheetFlag()

    var body: some View {
        LabeledContent("API-sleutel") {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    Group {
                        if visibility.isShown {
                            TextField("API-sleutel", text: $key, prompt: Text("Leeg voor een lokale server"))
                        } else {
                            SecureField("API-sleutel", text: $key, prompt: Text("Leeg voor een lokale server"))
                        }
                    }
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .font(.body.monospaced())
                    Button {
                        visibility.isShown.toggle()
                    } label: {
                        Image(systemName: visibility.isShown ? "eye.slash" : "eye")
                    }
                    .buttonStyle(.borderless)
                    .help(visibility.isShown ? String(localized: "Verberg de sleutel") : String(localized: "Toon de sleutel"))
                }
                Text(ProviderInput.keySummary(key) ?? String(localized: "Geen sleutel"))
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// What the app sends with each request, with the key shortened, so you can compare it with your gateway's example.
private struct SentHeadersView: View {
    let headers: [String: String]

    var body: some View {
        LabeledContent("Wordt verstuurd") {
            VStack(alignment: .trailing, spacing: 2) {
                if headers.isEmpty {
                    Text("Geen sleutel").foregroundStyle(.secondary)
                }
                ForEach(ProviderInput.headerLines(headers), id: \.self) { line in
                    Text(verbatim: line)
                }
            }
            .font(.caption.monospaced())
            .textSelection(.enabled)
        }
    }
}
