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
    @StateObject private var graphAccount = GraphAccount()

    var body: some View {
        TabView {
            general.tabItem { Label("Algemeen", systemImage: "gearshape") }
            transcriptionTab.tabItem { Label("Transcriptie", systemImage: "waveform") }
            summaryTab.tabItem { Label("Samenvatting", systemImage: "text.alignleft") }
            ProvidersTab(settings: settings).tabItem { Label("Providers", systemImage: "network") }
            OutlookTeamsTab(account: graphAccount).tabItem { Label("Outlook / Teams", systemImage: "calendar") }
        }
        .frame(width: 600, height: 620)
    }

    private var general: some View {
        Form {
            Section("App") {
                Toggle("Start bij inloggen", isOn: Binding(
                    get: { launchAtLogin.isEnabled },
                    set: { launchAtLogin.setEnabled($0) }
                ))
                if let error = launchAtLogin.lastError {
                    Text(error).foregroundStyle(.red)
                }
                DockRow()
                LanguageRow()
                ThemeRow()
            }
            Section("Opnemen") {
                MicrophonePicker()
            }
            PermissionsSection()
            Section("Updates") {
                Toggle("Automatisch bijwerken", isOn: $updater.automaticallyUpdate)
                UpdateRow(updater: updater)
            }
        }
        .formStyle(.grouped)
    }

    /// Internal so the README screenshot can show this tab: off screen the tab bar is not drawn.
    var transcriptionTab: some View {
        let hardware = transcription.hardware
        let recommended = LocalTranscriptionAdvisor.recommendedModelID(on: hardware)
        return Form {
            Section("Standaard") {
                EngineChoicePicker(title: "Standaardmodel", groups: transcription.choices, selection: Binding(
                    get: { transcription.defaultChoice },
                    set: { if let choice = $0 { settings.transcription.defaultChoice = choice } }
                ), fillsRow: true)
            }

            Section("Sprekers") {
                TextField("Jouw naam", text: $settings.myName, prompt: Text("Ik"))
                Text("Staat in het transcript en de samenvatting in plaats van \"Ik\".")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Toggle("Andere deelnemers uit elkaar houden", isOn: $settings.transcription.detectsSpeakers)
                    .disabled(!hardware.isAppleSilicon)
                Text("Herkent hoeveel mensen er via Teams praten en noemt ze Spreker 1, Spreker 2. Een naam geef je boven het transcript. Draait op deze Mac; de modellen worden de eerste keer gedownload.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                SpeakerThresholdSlider(threshold: $settings.transcription.speakerMergeThreshold)
                    .disabled(!hardware.isAppleSilicon || !settings.transcription.detectsSpeakers)
                Text("Komt één persoon als twee sprekers in het transcript, schuif dan naar Minder sprekers. Per meeting kun je dit aanpassen bij Transcriberen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Section("Lokaal (ingebouwd)") {
                if LocalTranscriptionAdvisor.supportsParakeet(on: hardware) {
                    ModelDownloadRow(
                        name: "Parakeet v3",
                        detail: String(localized: "Snelst, 25 Europese talen, draait op de Neural Engine · 0,5 GB"),
                        isRecommended: recommended == LocalTranscriptionAdvisor.parakeetID,
                        isDownloaded: models.isParakeetDownloaded,
                        isDownloading: models.downloading.contains(LocalTranscriptionAdvisor.parakeetID),
                        download: models.downloadParakeet
                    )
                }
                ForEach(LocalWhisperModel.all) { model in
                    ModelDownloadRow(
                        name: "Whisper \(model.id)",
                        detail: "\(model.description) · \(model.sizeInGB.formatted(.number.locale(Locale(identifier: AppLanguage.current)))) GB",
                        isRecommended: recommended == model.id,
                        isDownloaded: models.isDownloaded(model),
                        isDownloading: models.downloading.contains(model.id),
                        download: { models.download(model) }
                    )
                }
                if let error = models.lastError {
                    Text(error).foregroundStyle(.red)
                }
            }

            ProviderModelSections(providers: settings.providers, models: $settings.transcription.providerModels) { provider in
                provider.isOpenRouter ? TranscriptionSettings.remoteModelSuggestions : []
            }
        }
        .formStyle(.grouped)
    }

    private var summaryTab: some View {
        Form {
            Section("Standaard") {
                EngineChoicePicker(title: "Standaardmodel", groups: summaries.choices, selection: Binding(
                    get: { summaries.defaultChoice },
                    set: { if let choice = $0 { settings.summary.defaultChoice = choice } }
                ), fillsRow: true)
            }

            Section("Lokaal (ingebouwd, llama.cpp)") {
                if let reason = LocalChatModelAdvisor.reasonForNoLocalModels(on: summaries.hardware) {
                    Text(reason).foregroundStyle(.secondary)
                } else {
                    ForEach(summaries.supportedLocalModels) { model in
                        ModelDownloadRow(
                            name: model.name,
                            detail: "\(model.description) · \(model.sizeInGB.formatted(.number.locale(Locale(identifier: AppLanguage.current)))) GB",
                            isRecommended: model == LocalChatModelAdvisor.recommended(on: summaries.hardware),
                            isDownloaded: models.isDownloaded(model),
                            isDownloading: models.downloading.contains(model.id),
                            download: { models.download(model) }
                        )
                    }
                    Text("De app start het model zelf en stopt het na 5 minuten zonder gebruik. Vereist: brew install llama.cpp")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            ProviderModelSections(providers: settings.providers, models: $settings.summary.providerModels) { provider in
                provider.isOpenRouter ? SummarySettings.remoteModelSuggestions : []
            }

            Section("Instructies voor het model") {
                TextEditor(text: $settings.summary.instructions)
                    .font(.body.monospaced())
                    .frame(height: 160)
                Button("Standaardinstructies herstellen") {
                    settings.summary.instructions = SummaryPrompt.defaultInstructions
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// A model you download in Settings: name, size, and a download button or its state.
private struct ModelDownloadRow: View {
    let name: String
    let detail: String
    let isRecommended: Bool
    let isDownloaded: Bool
    let isDownloading: Bool
    let download: () -> Void

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                HStack(spacing: 6) {
                    Text(name)
                    if isRecommended {
                        Text("Aanbevolen voor deze Mac")
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(.green.opacity(0.2), in: Capsule())
                    }
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if isDownloaded {
                Text("Gedownload").foregroundStyle(.secondary)
            } else if isDownloading {
                ProgressView().controlSize(.small)
            } else {
                Button("Download", action: download)
            }
        }
    }
}
