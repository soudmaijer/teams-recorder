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
    @ObservedObject var graphAccount: GraphAccount
    @AppStorage(MicrophonePreference.echoCancellationKey) private var echoCancellation = true
    @AppStorage(AutoProcessing.transcribeKey) private var autoTranscribe = false
    @AppStorage(AutoProcessing.summarizeKey) private var autoSummarize = false

    var body: some View {
        TabView {
            general.tabItem { Label("Algemeen", systemImage: "gearshape") }
            transcriptionTab.tabItem { Label("Transcriptie", systemImage: "waveform") }
            summaryTab.tabItem { Label("Samenvatting", systemImage: "text.alignleft") }
            ProvidersTab(settings: settings).tabItem { Label("Providers", systemImage: "network") }
            OutlookTeamsTab(account: graphAccount).tabItem { Label("Outlook / Teams", systemImage: "calendar") }
            ErrorLogTab(log: ErrorLog.shared).tabItem { Label("Foutlog", systemImage: "exclamationmark.triangle") }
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
                    ErrorView(error: error)
                }
                DockRow()
                LanguageRow()
                ThemeRow()
            }
            Section("Opnemen") {
                MicrophonePicker()
                Toggle("Echo-onderdrukking", isOn: $echoCancellation)
                Text("Haalt het geluid van je speakers uit de microfoon. Zet uit als je microfoon vreemd klinkt.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Na de opname") {
                Toggle("Automatisch transcriberen", isOn: $autoTranscribe)
                Toggle("Automatisch samenvatten", isOn: $autoSummarize)
                    .disabled(!autoTranscribe)
                Text(autoProcessingNote)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            PermissionsSection()
            Section("Updates") {
                Toggle("Automatisch bijwerken", isOn: $updater.automaticallyUpdate)
                UpdateRow(updater: updater)
            }
        }
        .formStyle(.grouped)
    }

    /// Which default models run, and where the transcript goes for a summary with a provider.
    private var autoProcessingNote: String {
        let transcriptionModel = transcription.defaultChoice.map { EngineChoices.label(for: $0, providers: settings.providers) } ?? String(localized: "geen standaardmodel")
        var note = String(localized: "Transcriberen met \(transcriptionModel).")
        if autoTranscribe && autoSummarize, let choice = summaries.defaultChoice {
            let model = EngineChoices.label(for: choice, providers: settings.providers)
            note += " " + (choice.isLocal
                ? String(localized: "Samenvatten met \(model), op deze Mac.")
                : String(localized: "Samenvatten met \(model): de transcripttekst gaat naar deze provider."))
        } else if autoTranscribe && autoSummarize {
            note += " " + String(localized: "Kies een standaardmodel voor samenvattingen.")
        }
        return note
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
                InputField(label: "Jouw naam", text: $settings.myName, prompt: Text("Ik"))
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
                        download: models.downloadParakeet,
                        removal: ModelRemoval(size: ModelCleanup.size(models.parakeetBytes),
                                              blocker: transcriptionBlocker(LocalTranscriptionAdvisor.parakeetID),
                                              remove: models.removeParakeet)
                    )
                }
                ForEach(LocalWhisperModel.all) { model in
                    ModelDownloadRow(
                        name: "Whisper \(model.id)",
                        detail: "\(model.description) · \(model.sizeInGB.formatted(.number.locale(Locale(identifier: AppLanguage.current)))) GB",
                        isRecommended: recommended == model.id,
                        isDownloaded: models.isDownloaded(model),
                        isDownloading: models.downloading.contains(model.id),
                        download: { models.download(model) },
                        removal: ModelRemoval(size: ModelCleanup.size(models.bytes(of: model)),
                                              blocker: transcriptionBlocker(model.id),
                                              remove: { models.remove(model) })
                    )
                }
                if let error = models.lastError {
                    ErrorView(error: error)
                }
            }

            ProviderModelSections(providers: settings.providers.filter(\.kind.transcribes), models: $settings.transcription.providerModels) { provider in
                provider.isOpenRouter ? TranscriptionSettings.remoteModelSuggestions : []
            }
        }
        .formStyle(.grouped)
    }

    var summaryTab: some View {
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
                            download: { models.download(model) },
                            removal: ModelRemoval(size: ModelCleanup.size(models.bytes(of: model)),
                                                  blocker: summaryBlocker(model.id),
                                                  remove: {
                                                      summaries.releaseLocalModel()
                                                      models.remove(model)
                                                  })
                        )
                    }
                    Text("De app start het model zelf en stopt het na 5 minuten zonder gebruik. Vereist: brew install llama.cpp")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            StrayModelFilesSection(models: models)

            ProviderModelSections(providers: settings.providers, models: $settings.summary.providerModels) { provider in
                provider.isOpenRouter ? SummarySettings.remoteModelSuggestions : []
            }

            Section("Instructies voor het model") {
                TextEditor(text: $settings.summary.instructions)
                    .font(.body.monospaced())
                    .frame(height: 160)
                Text("In het Engels, omdat modellen die het nauwkeurigst volgen. De samenvatting komt in de taal die je kiest.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button("Standaardinstructies herstellen") {
                    settings.summary.instructions = SummaryPrompt.defaultInstructions
                }
            }
        }
        .formStyle(.grouped)
    }
}

/// A model you download in Settings: name, size, and a download button or its state.
/// Blocks removing a model that is the default or could be in use.
extension SettingsView {
    func transcriptionBlocker(_ id: String) -> ModelCleanup.Blocker? {
        let defaultChoice = transcription.defaultChoice
        return ModelCleanup.blocker(for: id, defaultModelIDs: defaultChoice?.isLocal == true ? [defaultChoice!.model] : [],
                                    isWorking: transcription.isBusy, downloading: models.downloading)
    }

    func summaryBlocker(_ id: String) -> ModelCleanup.Blocker? {
        let defaultChoice = summaries.defaultChoice
        return ModelCleanup.blocker(for: id, defaultModelIDs: defaultChoice?.isLocal == true ? [defaultChoice!.model] : [],
                                    isWorking: summaries.isBusy, downloading: models.downloading)
    }
}

/// How a downloaded model can be removed: its size on disk, and why not, when it cannot.
struct ModelRemoval {
    let size: String
    let blocker: ModelCleanup.Blocker?
    let remove: () -> Void
}

/// Files in the models folder that belong to no model, each with a button to remove it.
private struct StrayModelFilesSection: View {
    @ObservedObject var models: ModelLibrary

    var body: some View {
        let entries = models.strayEntries
        if !entries.isEmpty {
            Section("Overige bestanden in de modelmap") {
                ForEach(entries, id: \.name) { entry in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(entry.name).lineLimit(1).truncationMode(.middle)
                            Text(ModelCleanup.size(entry.bytes)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        RemoveButton(name: entry.name, size: ModelCleanup.size(entry.bytes), blocker: nil) { models.removeStray(entry.name) }
                    }
                }
                Text("Deze bestanden horen bij geen enkel model, bijvoorbeeld een afgebroken download.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// "Verwijderen" with a confirmation that says how much space comes free.
private struct RemoveButton: View {
    let name: String
    let size: String
    let blocker: ModelCleanup.Blocker?
    let remove: () -> Void
    @StateObject private var confirmation = SheetFlag()

    var body: some View {
        Button("Verwijderen", role: .destructive) { confirmation.isShown = true }
            .disabled(blocker != nil)
            .help(blocker?.explanation ?? String(localized: "Verwijder \(name) van deze Mac (\(size))."))
            .confirmationDialog(String(localized: "\(name) verwijderen?"), isPresented: $confirmation.isShown) {
                Button("Verwijderen", role: .destructive, action: remove)
            } message: {
                Text("\(size) komt vrij. Je kunt het later opnieuw downloaden.")
            }
    }
}

private struct ModelDownloadRow: View {
    let name: String
    let detail: String
    let isRecommended: Bool
    let isDownloaded: Bool
    let isDownloading: Bool
    let download: () -> Void
    var removal: ModelRemoval? = nil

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
                if let removal {
                    RemoveButton(name: name, size: removal.size, blocker: removal.blocker, remove: removal.remove)
                }
            } else if isDownloading {
                ProgressView().controlSize(.small)
            } else {
                Button("Download", action: download)
            }
        }
    }
}
