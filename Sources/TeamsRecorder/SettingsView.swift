import SwiftUI
import TeamsRecorderCore

/// The only place where providers and models are configured. Order is always Lokaal, then Remote.
struct SettingsView: View {
    @ObservedObject var settings: SettingsStore
    @ObservedObject var updater: Updater
    @ObservedObject var models: ModelLibrary
    @ObservedObject var transcription: TranscriptionService
    @ObservedObject var summaries: SummaryService
    @StateObject private var launchAtLogin = LaunchAtLogin()

    var body: some View {
        Form {
            Section("Algemeen") {
                Toggle("Start bij inloggen", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                if let error = launchAtLogin.lastError {
                    Text(error).foregroundStyle(.red)
                }
                AccessibilityRow()
                Toggle("Automatisch bijwerken", isOn: $updater.automaticallyUpdate)
                UpdateRow(updater: updater)
            }

            Section("Transcriptie") {
                EngineChoicePicker(title: "Standaardmodel", groups: transcription.choices, selection: Binding(
                    get: { transcription.defaultChoice },
                    set: { if let choice = $0 { settings.transcription.defaultChoice = choice } }
                ), fillsRow: true)
            }

            Section("Transcriptie: lokaal (whisper.cpp)") {
                ForEach(LocalWhisperModel.all) { model in
                    LocalModelRow(model: model, models: models)
                }
                if let error = models.lastError {
                    Text(error).foregroundStyle(.red)
                }
            }

            Section("Transcriptie: remote (OpenAI-compatibel)") {
                TextField("Basis-URL", text: $settings.transcription.remoteBaseURL)
                SecureField("API-sleutel", text: $settings.remoteAPIKey)
                ModelListEditor(models: $settings.transcription.remoteModels, suggestions: TranscriptionSettings.remoteModelSuggestions)
            }

            Section("Samenvatting") {
                EngineChoicePicker(title: "Standaardmodel", groups: summaries.choices, selection: Binding(
                    get: { summaries.defaultChoice },
                    set: { if let choice = $0 { settings.summary.defaultChoice = choice } }
                ), fillsRow: true)
                VStack(alignment: .leading) {
                    Text("Instructies voor het model")
                    TextEditor(text: $settings.summary.instructions)
                        .font(.body.monospaced())
                        .frame(height: 160)
                    Button("Standaardinstructies herstellen") {
                        settings.summary.instructions = SummaryPrompt.defaultInstructions
                    }
                }
            }

            Section("Samenvatting: lokaal (llama.cpp)") {
                if let reason = LocalChatModelAdvisor.reasonForNoLocalModels(on: summaries.hardware) {
                    Text(reason).foregroundStyle(.secondary)
                } else {
                    ForEach(summaries.supportedLocalModels) { model in
                        LocalChatModelRow(
                            model: model,
                            isRecommended: model == LocalChatModelAdvisor.recommended(on: summaries.hardware),
                            models: models
                        )
                    }
                    Text("De app start het model zelf en stopt het na 5 minuten zonder gebruik. Vereist: brew install llama.cpp")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Samenvatting: eigen server (Ollama, LM Studio, llama-server)") {
                TextField("Basis-URL", text: $settings.summary.localBaseURL)
                ModelListEditor(models: $settings.summary.localModels, suggestions: [])
            }

            Section("Samenvatting: remote (OpenRouter, OpenAI)") {
                TextField("Basis-URL", text: $settings.summary.remoteBaseURL)
                SecureField("API-sleutel", text: $settings.summaryAPIKey)
                ModelListEditor(models: $settings.summary.remoteModels, suggestions: SummarySettings.remoteModelSuggestions)
            }
        }
        .formStyle(.grouped)
        .frame(width: 600, height: 720)
    }
}

private struct LocalModelRow: View {
    let model: LocalWhisperModel
    @ObservedObject var models: ModelLibrary

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text(model.id)
                Text("\(model.description) · \(model.sizeInGB.formatted()) GB").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if models.isDownloaded(model) {
                Text("Gedownload").foregroundStyle(.secondary)
            } else if models.downloading.contains(model.id) {
                ProgressView().controlSize(.small)
            } else {
                Button("Download") { models.download(model) }
            }
        }
    }
}

private struct LocalChatModelRow: View {
    let model: LocalChatModel
    let isRecommended: Bool
    @ObservedObject var models: ModelLibrary

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                HStack(spacing: 6) {
                    Text(model.name)
                    if isRecommended {
                        Text("Aanbevolen voor deze Mac")
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.green.opacity(0.2), in: Capsule())
                    }
                }
                Text("\(model.description) · \(model.sizeInGB.formatted()) GB").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if models.isDownloaded(model) {
                Text("Gedownload").foregroundStyle(.secondary)
            } else if models.downloading.contains(model.id) {
                ProgressView().controlSize(.small)
            } else {
                Button("Download") { models.download(model) }
            }
        }
    }
}
