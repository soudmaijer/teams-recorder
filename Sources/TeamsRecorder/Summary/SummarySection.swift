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

    init(recording: Recording, service: SummaryService, transcriptRevision: Int, isTranscribing: Bool) {
        self.isTranscribing = isTranscribing
        self.recording = recording
        self.service = service
        self.transcriptRevision = transcriptRevision
        _options = StateObject(wrappedValue: SummaryOptions(choice: service.defaultChoice))
    }

    var body: some View {
        let summary = service.revision >= 0 && transcriptRevision >= 0 ? service.summary(for: recording) : nil
        let hasTranscript = transcriptRevision >= 0 && FileManager.default.fileExists(atPath: recording.transcriptFile.path)

        DetailSection(title: "Samenvatting") {
            VStack(alignment: .leading, spacing: 12) {
                if summary == nil {
                    controls(hasSummary: false, hasTranscript: hasTranscript)
                }
                if service.status[recording.id] == nil && (isTranscribing || !hasTranscript) {
                    Text(isTranscribing
                         ? "Het transcript wordt gemaakt. Zodra het klaar is, kun je hier een samenvatting maken."
                         : "Deze meeting heeft nog geen samenvatting. Daarvoor is eerst een transcript nodig: maak dat in de tab Transcript.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let summary {
                    GeneratedByLine(engine: summary.engine, createdAt: summary.createdAt, file: recording.summaryMarkdownFile)
                    // Scrolls in its own box like the transcript, so a long summary does not push the page away.
                    ScrollView {
                        MarkdownView(markdown: summary.markdown)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.trailing, 12)
                    }
                    .frame(maxHeight: 600)
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollBounceBehavior(.basedOnSize)
                    .textBlockStyle()
                    .overlay(alignment: .topTrailing) {
                        CopyButton { summary.markdown }.padding(8)
                    }
                    // Under the summary: once there is one, summarizing again is the exception.
                    controls(hasSummary: true, hasTranscript: hasTranscript)
                }
            }
        }
    }

    private func controls(hasSummary: Bool, hasTranscript: Bool) -> some View {
        HStack {
            switch service.status[recording.id] {
            case .running(let progress):
                RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) }
            case .failed(let message):
                summarizeButton(hasSummary: hasSummary)
                Text(message).foregroundStyle(.red).lineLimit(3)
            case nil:
                summarizeButton(hasSummary: hasSummary)
                    .disabled(!hasTranscript || isTranscribing)
            }
        }
    }

    private func summarizeButton(hasSummary: Bool) -> some View {
        Button(hasSummary ? String(localized: "Opnieuw samenvatten…") : String(localized: "Samenvatten…")) {
            options.language = SummaryLanguage.detected(in: service.transcriptTracks(of: recording), fallback: AppLanguage.current)
            options.isShowingDialog = true
        }
        .sheet(isPresented: $options.isShowingDialog) {
            StartDialog(
                title: String(localized: "Samenvatten"),
                startTitle: String(localized: "Begin met samenvatten"),
                canStart: options.choice != nil,
                onStart: { if let choice = options.choice { service.summarize(recording, using: choice, language: options.language) } }
            ) {
                EngineChoicePicker(groups: service.choices, selection: $options.choice, fillsRow: true)
                Picker("Taal", selection: $options.language) {
                    ForEach(SummaryLanguage.options, id: \.self) { Text(SummaryLanguage.label($0)).tag($0) }
                }
                Text("Standaard de taal van het transcript.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

final class SummaryOptions: ObservableObject {
    @Published var choice: EngineChoice?
    @Published var isShowingDialog = false
    @Published var language = AppLanguage.current

    init(choice: EngineChoice?) {
        self.choice = choice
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
