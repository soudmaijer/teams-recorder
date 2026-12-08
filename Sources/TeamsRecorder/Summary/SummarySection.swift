import SwiftUI
import TeamsRecorderCore

/// Shows the summary of a recording, or lets you make one.
struct SummarySection: View {
    let recording: Recording
    @ObservedObject var service: SummaryService
    /// Reloads the section when a transcript appears, so the button becomes useful.
    let transcriptRevision: Int
    @StateObject private var options: SummaryOptions

    init(recording: Recording, service: SummaryService, transcriptRevision: Int) {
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
                if service.status[recording.id] == nil && !hasTranscript {
                    Text("Om een samenvatting te maken is een transcript van de audio nodig. Ga naar de tab Transcript om dat te maken.")
                        .foregroundStyle(.secondary)
                }
                if let summary {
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
                    GeneratedByLine(engine: summary.engine, createdAt: summary.createdAt, file: recording.summaryMarkdownFile)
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
                    .disabled(!hasTranscript)
            }
        }
    }

    private func summarizeButton(hasSummary: Bool) -> some View {
        Button(hasSummary ? String(localized: "Opnieuw samenvatten…") : String(localized: "Samenvatten…")) {
            options.isShowingDialog = true
        }
        .sheet(isPresented: $options.isShowingDialog) {
            StartDialog(
                title: String(localized: "Samenvatten"),
                startTitle: String(localized: "Begin met samenvatten"),
                canStart: options.choice != nil,
                onStart: { if let choice = options.choice { service.summarize(recording, using: choice) } }
            ) {
                EngineChoicePicker(groups: service.choices, selection: $options.choice, fillsRow: true)
            }
        }
    }
}

final class SummaryOptions: ObservableObject {
    @Published var choice: EngineChoice?
    @Published var isShowingDialog = false

    init(choice: EngineChoice?) {
        self.choice = choice
    }
}

/// Renders the Markdown a summary uses: `##` headings, bullet lists and inline styling.
struct MarkdownView: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(markdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                lineView(line)
            }
        }
        .textSelection(.enabled)
    }

    @ViewBuilder
    private func lineView(_ line: String) -> some View {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("#") {
            Text(inline(trimmed.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)))
                .font(.headline)
                .padding(.top, 8)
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
