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
                    if service.status[recording.id] == nil {
                        Text(hasAudio
                             ? "Deze meeting heeft nog geen transcript. Klik op Transcriberen om de audio om te zetten naar tekst. Daarna kun je ook een samenvatting maken."
                             : "Deze meeting heeft geen transcript, en de audio is verwijderd. Zonder audio kan er geen transcript meer gemaakt worden.")
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    controls(hasTranscript: false)
                }
                if let transcript {
                    GeneratedByLine(engine: transcript.engine, createdAt: transcript.createdAt, file: recording.transcriptMarkdownFile, tracks: transcript.languageTracks,
                                    copyText: { transcript.markdown(names: names) },
                                    redo: { options.isShowingDialog = true },
                                    canRedo: hasAudio && !isRunning,
                                    speakers: { options.isShowingSpeakers = true },
                                    progress: runningProgress)
                    // An error of a new run sits above the box (the box reaches down to the player); the progress is top right.
                    controls(hasTranscript: true)
                    .sheet(isPresented: $options.isShowingSpeakers) {
                        SpeakerNamesDialog(names: names, otherSpeakers: transcript.otherSpeakerNumbers, naming: naming)
                    }
                    if transcript.segments.isEmpty {
                        Text("Geen spraak gevonden.").foregroundStyle(.secondary)
                    }
                    // A long meeting has hundreds of segments: they scroll in their own box, so the summary stays in reach.
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(Array(transcript.readableSegments.enumerated()), id: \.offset) { _, segment in
                                SegmentRow(segment: segment, label: names.label(for: segment), numbered: names.hasNumberedSpeakers)
                            }
                        }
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

    @ViewBuilder
    private func controls(hasTranscript: Bool) -> some View {
        HStack {
            switch service.status[recording.id] {
            case .running(let progress):
                // With a result, the progress sits top right on the line with the buttons.
                if !hasTranscript {
                    RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) }
                }
            case .failed(let message):
                if !hasTranscript { transcribeButton() }
                Text(message).foregroundStyle(.red).lineLimit(3)
            case nil:
                if !hasTranscript { transcribeButton() }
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

    private var runningProgress: AnyView? {
        guard case .running(let progress) = service.status[recording.id] else { return nil }
        return AnyView(RunningProgressView(fraction: progress.fraction) { progress.text(at: $0) })
    }

    private var isRunning: Bool {
        if case .running = service.status[recording.id] { return true }
        return false
    }

    private func transcribeButton() -> some View {
        Button("Transcriberen…") {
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
    @Published var isShowingSpeakers = false

    init(choice: EngineChoice?, speakerThreshold: Double) {
        self.choice = choice
        self.speakerThreshold = speakerThreshold
    }
}

private struct SegmentRow: View {
    let segment: TranscriptSegment
    let label: String
    let numbered: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(Transcript.timestamp(segment.start))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(SpeakerColor.color(for: segment, numbered: numbered))
                .frame(width: 110, alignment: .leading)
                .lineLimit(1)
            Text(segment.text)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Each speaker its own color: you in the accent color, the others from a fixed palette by speaker number.
enum SpeakerColor {
    private static let others: [Color] = [.orange, .green, .purple, .pink, .teal, .brown, .indigo, .mint]

    static func color(for segment: TranscriptSegment, numbered: Bool) -> Color {
        switch SpeakerPalette.choice(for: segment, numbered: numbered) {
        case .me: .accentColor
        case .unknown: .secondary
        case .other(let index): others[index % others.count]
        }
    }
}

/// What a meeting does when you name a speaker above its transcript.
struct SpeakerNaming {
    let setOthersName: (String) -> Void
    /// All names at once: saving them one by one from the same recording would keep only the last.
    let setSpeakerNames: ([Int: String]) -> Void
}

/// Names the speakers of one meeting; your own name is in Settings.
private struct SpeakerNamesDialog: View {
    let otherSpeakers: [Int]
    let naming: SpeakerNaming
    @StateObject private var editor: SpeakerNamesEditor

    init(names: SpeakerNames, otherSpeakers: [Int], naming: SpeakerNaming) {
        self.otherSpeakers = otherSpeakers
        self.naming = naming
        _editor = StateObject(wrappedValue: SpeakerNamesEditor(names: names, otherSpeakers: otherSpeakers))
    }

    var body: some View {
        StartDialog(title: String(localized: "Sprekers benoemen"), startTitle: String(localized: "Bewaren"), canStart: true, onStart: save) {
            LabeledContent("Jij", value: editor.myName)
            if otherSpeakers.isEmpty {
                InputField(label: LocalizedStringKey(Speaker.others.label), text: $editor.others, prompt: Text(Speaker.others.label))
            } else {
                ForEach(otherSpeakers, id: \.self) { number in
                    let label = String(localized: "Spreker \(number)")
                    InputField(label: LocalizedStringKey(label), text: editor.binding(for: number), prompt: Text(label))
                }
            }
            Text("Je eigen naam staat in Instellingen.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    private func save() {
        if otherSpeakers.isEmpty {
            naming.setOthersName(editor.others)
        } else {
            naming.setSpeakerNames(Dictionary(uniqueKeysWithValues: otherSpeakers.map { ($0, editor.numbered[$0] ?? "") }))
        }
    }
}

final class SpeakerNamesEditor: ObservableObject {
    let myName: String
    @Published var others: String
    @Published var numbered: [Int: String]

    init(names: SpeakerNames, otherSpeakers: [Int]) {
        myName = names.sideLabel(for: .me)
        others = names.others ?? ""
        numbered = names.numbered
    }

    func binding(for number: Int) -> Binding<String> {
        Binding(get: { self.numbered[number] ?? "" }, set: { self.numbered[number] = $0 })
    }
}
