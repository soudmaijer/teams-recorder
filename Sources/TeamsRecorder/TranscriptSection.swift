import SwiftUI
import TeamsRecorderCore

/// Shows the transcript of a recording, or lets you start one.
struct TranscriptSection: View {
    let recording: Recording
    @ObservedObject var service: TranscriptionService
    /// Without audio there is nothing to transcribe again.
    let hasAudio: Bool
    @StateObject private var options: TranscriptOptions

    init(recording: Recording, service: TranscriptionService, hasAudio: Bool) {
        self.recording = recording
        self.service = service
        self.hasAudio = hasAudio
        _options = StateObject(wrappedValue: TranscriptOptions(choice: service.defaultChoice))
    }

    var body: some View {
        // Reading `revision` makes the section reload after a transcript is saved.
        let transcript = service.revision >= 0 ? service.transcript(for: recording) : nil

        DetailSection(title: "Transcript") {
            VStack(alignment: .leading, spacing: 12) {
                controls(hasTranscript: transcript != nil)
                if let transcript {
                    if transcript.segments.isEmpty {
                        Text("Geen spraak gevonden.").foregroundStyle(.secondary)
                    }
                    // A long meeting has hundreds of segments: they scroll in their own box, so the summary stays in reach.
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(transcript.segments.enumerated()), id: \.offset) { _, segment in
                                SegmentRow(segment: segment)
                            }
                        }
                        .padding(.trailing, 12)
                    }
                    .frame(maxHeight: 360)
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollBounceBehavior(.basedOnSize)
                    .textBlockStyle()
                    .overlay(alignment: .topTrailing) {
                        CopyButton { transcript.markdown }.padding(8)
                    }
                    GeneratedByLine(engine: transcript.engine, createdAt: transcript.createdAt, file: recording.transcriptMarkdownFile)
                }
            }
        }
    }

    @ViewBuilder
    private func controls(hasTranscript: Bool) -> some View {
        HStack {
            EngineChoicePicker(groups: service.choices, selection: $options.choice)
            Picker("Taal", selection: $options.language) {
                ForEach(TranscriptionLanguage.allCases) { Text($0.label).tag($0) }
            }
            .fixedSize()
            switch service.status[recording.id] {
            case .running(let progress):
                RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) }
            case .failed(let message):
                transcribeButton(hasTranscript: hasTranscript)
                Text(message).foregroundStyle(.red).lineLimit(3)
            case nil:
                transcribeButton(hasTranscript: hasTranscript)
            }
        }
    }

    private func transcribeButton(hasTranscript: Bool) -> some View {
        Button(hasTranscript ? String(localized: "Opnieuw transcriberen") : String(localized: "Transcriberen")) {
            if let choice = options.choice {
                service.enqueue(recording, language: options.language, using: choice)
            }
        }
        .disabled(options.choice == nil || !hasAudio)
    }
}

final class TranscriptOptions: ObservableObject {
    @Published var language: TranscriptionLanguage = .automatic
    @Published var choice: EngineChoice?

    init(choice: EngineChoice?) {
        self.choice = choice
    }
}

private struct SegmentRow: View {
    let segment: TranscriptSegment

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Transcript.timestamp(segment.start))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(segment.speaker.label)
                .font(.caption.bold())
                .foregroundStyle(segment.speaker == .me ? Color.accentColor : Color.orange)
                .frame(width: 60, alignment: .leading)
            Text(segment.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
