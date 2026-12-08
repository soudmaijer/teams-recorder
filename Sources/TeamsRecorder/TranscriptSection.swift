import SwiftUI
import TeamsRecorderCore

/// Shows the transcript of a recording, or lets you start one.
struct TranscriptSection: View {
    let recording: Recording
    @ObservedObject var service: TranscriptionService
    /// Without audio there is nothing to transcribe again.
    let hasAudio: Bool
    let naming: SpeakerNaming
    @StateObject private var options: TranscriptOptions

    init(recording: Recording, service: TranscriptionService, hasAudio: Bool, naming: SpeakerNaming) {
        self.recording = recording
        self.service = service
        self.hasAudio = hasAudio
        self.naming = naming
        _options = StateObject(wrappedValue: TranscriptOptions(choice: service.defaultChoice, speakerThreshold: service.defaultSpeakerThreshold))
    }

    var body: some View {
        // Reading `revision` makes the section reload after a transcript is saved.
        let transcript = service.revision >= 0 ? service.transcript(for: recording) : nil
        let names = service.speakerNames(for: recording)

        DetailSection(title: "Transcript") {
            VStack(alignment: .leading, spacing: 12) {
                if transcript == nil {
                    controls(hasTranscript: false)
                }
                if let transcript {
                    SpeakerNamesRow(names: names, otherSpeakers: transcript.otherSpeakerNumbers, naming: naming)
                    if transcript.segments.isEmpty {
                        Text("Geen spraak gevonden.").foregroundStyle(.secondary)
                    }
                    // A long meeting has hundreds of segments: they scroll in their own box, so the summary stays in reach.
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(transcript.segments.enumerated()), id: \.offset) { _, segment in
                                SegmentRow(segment: segment, label: names.label(for: segment.speaker))
                            }
                        }
                        .padding(.trailing, 12)
                    }
                    .frame(maxHeight: 600)
                    .fixedSize(horizontal: false, vertical: true)
                    .scrollBounceBehavior(.basedOnSize)
                    .textBlockStyle()
                    .overlay(alignment: .topTrailing) {
                        CopyButton { transcript.markdown(names: names) }.padding(8)
                    }
                    GeneratedByLine(engine: transcript.engine, createdAt: transcript.createdAt, file: recording.transcriptMarkdownFile)
                    // Under the transcript: once there is one, transcribing again is the exception.
                    controls(hasTranscript: true)
                }
            }
        }
    }

    @ViewBuilder
    private func controls(hasTranscript: Bool) -> some View {
        HStack {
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
        .sheet(isPresented: $options.isShowingDialog) {
            StartDialog(
                title: String(localized: "Transcriberen"),
                startTitle: String(localized: "Begin met transcriberen"),
                canStart: options.choice != nil,
                onStart: start
            ) {
                EngineChoicePicker(groups: service.choices, selection: $options.choice, fillsRow: true)
                Picker("Taal", selection: $options.language) {
                    ForEach(TranscriptionLanguage.allCases) { Text($0.label).tag($0) }
                }
                if service.detectsSpeakers {
                    SpeakerThresholdSlider(threshold: $options.speakerThreshold)
                    Text("Komt één persoon als twee sprekers in het transcript, schuif dan naar Minder sprekers. Geldt alleen voor deze meeting; de standaard staat in Instellingen.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func transcribeButton(hasTranscript: Bool) -> some View {
        Button(hasTranscript ? String(localized: "Opnieuw transcriberen…") : String(localized: "Transcriberen…")) {
            options.isShowingDialog = true
        }
        .disabled(!hasAudio)
    }

    private func start() {
        if let choice = options.choice {
            service.enqueue(recording, language: options.language, using: choice, speakerThreshold: options.speakerThreshold)
        }
    }
}

final class TranscriptOptions: ObservableObject {
    @Published var language: TranscriptionLanguage = .automatic
    @Published var choice: EngineChoice?
    /// Starts at the setting; a change only applies to this meeting.
    @Published var speakerThreshold: Double
    @Published var isShowingDialog = false

    init(choice: EngineChoice?, speakerThreshold: Double) {
        self.choice = choice
        self.speakerThreshold = speakerThreshold
    }
}

private struct SegmentRow: View {
    let segment: TranscriptSegment
    let label: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Transcript.timestamp(segment.start))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(segment.speaker == .me ? Color.accentColor : Color.orange)
                .frame(width: 110, alignment: .leading)
                .lineLimit(1)
            Text(segment.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// What a meeting does when you name a speaker above its transcript.
struct SpeakerNaming {
    let setOthersName: (String) -> Void
    let setSpeakerName: (Int, String) -> Void
}

/// "Sprekers: Stephan · [Jarno]", or one field per recognized speaker: names per meeting, yours in Settings.
private struct SpeakerNamesRow: View {
    let names: SpeakerNames
    let otherSpeakers: [Int]
    let naming: SpeakerNaming

    var body: some View {
        HStack(spacing: 8) {
            Text("Sprekers:").foregroundStyle(.secondary)
            Text(names.label(for: .me)).foregroundStyle(Color.accentColor)
            if otherSpeakers.isEmpty {
                NameField(initial: names.others ?? "", placeholder: Speaker.others.label, save: naming.setOthersName)
            } else {
                ForEach(otherSpeakers, id: \.self) { number in
                    NameField(initial: names.numbered[number] ?? "", placeholder: String(localized: "Spreker \(number)")) {
                        naming.setSpeakerName(number, $0)
                    }
                }
            }
            Text("Enter om te bewaren").font(.caption).foregroundStyle(.secondary)
        }
        .font(.callout)
    }
}

/// A name you type and save with Return.
private struct NameField: View {
    let placeholder: String
    let save: (String) -> Void
    @StateObject private var editor: TitleEditor

    init(initial: String, placeholder: String, save: @escaping (String) -> Void) {
        self.placeholder = placeholder
        self.save = save
        _editor = StateObject(wrappedValue: TitleEditor(title: initial))
    }

    var body: some View {
        TextField(placeholder, text: $editor.title, prompt: Text(placeholder))
            .textFieldStyle(.roundedBorder)
            .frame(width: 150)
            .onSubmit { save(editor.title) }
    }
}
