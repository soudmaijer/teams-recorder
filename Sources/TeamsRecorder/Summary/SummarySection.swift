import SwiftUI
import TeamsRecorderCore

/// Shows the summary of a recording, or lets you make one.
struct SummarySection: View {
    let recording: Recording
    @ObservedObject var service: SummaryService
    /// Reloads the section when a transcript appears, so the button becomes useful.
    let transcriptRevision: Int
    /// While the transcript is being made, there is nothing to summarize yet.
    let isTranscribing: Bool
    @StateObject private var options: SummaryOptions
    @StateObject private var replaceSheet = SheetFlag()

    init(recording: Recording, service: SummaryService, transcriptRevision: Int, isTranscribing: Bool) {
        self.isTranscribing = isTranscribing
        self.recording = recording
        self.service = service
        self.transcriptRevision = transcriptRevision
        _options = StateObject(wrappedValue: SummaryOptions(choice: service.defaultChoice, focus: service.summary(for: recording)?.focus ?? ""))
    }

    var body: some View {
        let summary = service.revision >= 0 && transcriptRevision >= 0 ? service.summary(for: recording) : nil
        let hasTranscript = transcriptRevision >= 0 && FileManager.default.fileExists(atPath: recording.transcriptFile.path)

        DetailSection(title: "Samenvatting") {
            VStack(alignment: .leading, spacing: 12) {
                // Like the transcript: the explanation first, the button below it.
                if service.status[recording.id] == nil && (isTranscribing || !hasTranscript) {
                    Text(isTranscribing
                         ? "Het transcript wordt gemaakt. Zodra het klaar is, kun je hier een samenvatting maken."
                         : "Deze meeting heeft nog geen samenvatting. Daarvoor is eerst een transcript nodig: maak dat in de tab Transcript.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if summary == nil {
                    controls(hasSummary: false, hasTranscript: hasTranscript)
                }
                if let summary {
                    GeneratedByLine(engine: summary.engine, createdAt: summary.createdAt, file: recording.summaryMarkdownFile, languages: summary.language.map { [$0] }, copyText: { summary.markdown },
                                    redo: { options.isShowingDialog = true },
                                    canRedo: hasTranscript && !isTranscribing && !isRunning,
                                    replace: isRunning ? nil : { replaceSheet.isShown = true },
                                    progress: runningProgress)
                    .sheet(isPresented: $replaceSheet.isShown) {
                        ReplaceDialog(text: summary.markdown) { find, replacement, wholeWords in
                            service.replace(find, with: replacement, wholeWords: wholeWords, in: recording)
                        }
                    }
                    // An error of a new run sits above the box (the box reaches down to the player); the progress is top right.
                    controls(hasSummary: true, hasTranscript: hasTranscript)
                    // Scrolls in its own box like the transcript, so a long summary does not push the page away.
                    ScrollView {
                        MarkdownView(markdown: summary.markdown)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, 12)
                    }
                    .modifier(FitsPane())
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollBounceBehavior(.basedOnSize)
                    .textBlockStyle()
                }
            }
        }
    }

    private func controls(hasSummary: Bool, hasTranscript: Bool) -> some View {
        HStack {
            switch service.status[recording.id] {
            case .running(let progress):
                // With a result, the progress sits top right on the line with the buttons.
                if !hasSummary {
                    RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) }
                }
            case .failed(let message):
                if !hasSummary { summarizeButton() }
                Text(message).foregroundStyle(.red).lineLimit(3)
            case nil:
                if !hasSummary {
                    summarizeButton().disabled(!hasTranscript || isTranscribing)
                }
            }
        }
        .sheet(isPresented: $options.isShowingDialog) { startDialog }
    }

    private var runningProgress: AnyView? {
        guard case .running(let progress) = service.status[recording.id] else { return nil }
        return AnyView(RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) })
    }

    private var isRunning: Bool {
        if case .running = service.status[recording.id] { return true }
        return false
    }

    private func summarizeButton() -> some View {
        Button("Samenvatten…") { options.isShowingDialog = true }
    }

    private var startDialog: some View {
            StartDialog(
                title: String(localized: "Samenvatten"),
                startTitle: String(localized: "Begin met samenvatten"),
                canStart: options.choice != nil,
                onStart: { if let choice = options.choice { service.summarize(recording, using: choice, language: options.language.resolve(tracks: service.transcriptTracks(of: recording), appLanguage: AppLanguage.current), focus: options.focus) } }
            ) {
                EngineChoicePicker(groups: service.choices, selection: $options.choice, fillsRow: true)
                Picker("Taal", selection: $options.language) {
                    Text("Automatisch (zelfde als transcript)").tag(SummaryLanguage.Choice.automatic)
                    Text("Systeem").tag(SummaryLanguage.Choice.system)
                    Text("Nederlands").tag(SummaryLanguage.Choice.dutch)
                    Text("Engels").tag(SummaryLanguage.Choice.english)
                }
                FocusEditor(text: $options.focus)
                if service.readsInParts(recording, using: options.choice) {
                    Text("Deze meeting is lang: dit model leest hem in delen, en geeft namen per deel door. Een model van een provider leest hem in één keer, maar dan gaat het transcript naar die provider.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
    }
}

/// The focus of a summary: a label with its explanation, and a text area below it that takes a few lines.
struct FocusEditor: View {
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Focus")
            Text("Optioneel: waar de samenvatting vooral op moet letten.")
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: $text)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(height: 76)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.secondary.opacity(0.3)))
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("Bijvoorbeeld: feedback per student")
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .allowsHitTesting(false)
                    }
                }
        }
    }
}

final class SummaryOptions: ObservableObject {
    @Published var choice: EngineChoice?
    @Published var isShowingDialog = false
    @Published var language = SummaryLanguage.Choice.automatic
    @Published var focus: String

    init(choice: EngineChoice?, focus: String = "") {
        self.choice = choice
        self.focus = focus
    }
}

/// Renders the Markdown a summary uses: `##` headings, bullet lists and inline styling.
struct MarkdownView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                lineView(line, isFirst: index == 0)
            }
        }
        .textSelection(.enabled)
    }

    /// Without leading blank lines, so the first heading starts at the top like the transcript.
    private var lines: [String] {
        Array(markdown.components(separatedBy: "\n").drop { $0.trimmingCharacters(in: .whitespaces).isEmpty })
    }

    @ViewBuilder
    private func lineView(_ line: String, isFirst: Bool) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") {
            Text(inline(trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
                .font(.headline)
                .padding(.top, isFirst ? 0 : 8)
        } else if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•")
                Text(inline(String(trimmed.dropFirst(2))))
            }
        } else if !trimmed.isEmpty {
            Text(inline(trimmed))
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text)) ?? AttributedString(text)
    }
}
