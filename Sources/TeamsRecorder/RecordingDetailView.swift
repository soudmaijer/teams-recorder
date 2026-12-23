import AppKit
import SwiftUI
import TeamsRecorderCore

/// Stops the recording that runs now, from the meeting window.
struct ActiveRecordingControls {
    let stop: () -> Void
    let discard: () -> Void
}

struct RecordingDetailView: View {
    let recording: Recording
    /// Set while this meeting is being recorded.
    let activeControls: ActiveRecordingControls?
    private var isActive: Bool { activeControls != nil }
    let channels: LiveChannels
    @ObservedObject var transcription: TranscriptionService
    @ObservedObject var summaries: SummaryService
    let onRename: (String) -> Void
    let naming: SpeakerNaming
    let linking: MeetingLinking
    @StateObject private var linkSheet = SheetFlag()

    @StateObject private var titleEditor: TitleEditor
    @FocusState private var isTitleFocused: Bool
    @StateObject private var audio: AudioFiles
    /// The tab stays the same when you open another meeting.
    @AppStorage("detailTab") private var selectedTab = DetailTab.details

    init(recording: Recording, activeControls: ActiveRecordingControls?, channels: LiveChannels, store: RecordingStore, transcription: TranscriptionService, summaries: SummaryService, onRename: @escaping (String) -> Void, naming: SpeakerNaming, linking: MeetingLinking) {
        self.recording = recording
        self.activeControls = activeControls
        self.channels = channels
        self.transcription = transcription
        self.summaries = summaries
        self.onRename = onRename
        self.naming = naming
        self.linking = linking
        _titleEditor = StateObject(wrappedValue: TitleEditor(title: recording.metadata.title ?? ""))
        _audio = StateObject(wrappedValue: AudioFiles(recording: recording, store: store))
    }

    private var metadata: RecordingMetadata { recording.metadata }

    var body: some View {
        // The player sits under the scrolling content, not over it, so no button can end up behind it.
        VStack(spacing: 0) {
        GeometryReader { geometry in
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                header
                if isActive {
                    HStack(spacing: 16) {
                        Label("Deze meeting wordt nu opgenomen", systemImage: "record.circle.fill")
                            .foregroundStyle(.red)
                        if let activeControls {
                            Button("Opname stoppen", action: activeControls.stop)
                            Button("Opname stoppen en verwijderen", role: .destructive, action: activeControls.discard)
                        }
                    }
                    if recording.metadata.isAdHoc { AccessibilityWarning() }
                    LiveChannelsSection(channels: channels)
                    participants
                    invitation
                } else {
                    switch selectedTab {
                    case .details:
                        // Reading `revision` updates the delete button once a transcript is saved.
                        AudioSection(recording: recording, hasTranscript: transcription.revision >= 0 && transcription.hasTranscript(recording), audio: audio)
                        participants
                        invitation
                    case .transcript:
                        TranscriptSection(recording: recording, service: transcription, hasAudio: audio.exists, naming: naming)
                    case .summary:
                        SummarySection(recording: recording, service: summaries, transcriptRevision: transcription.revision,
                                       isTranscribing: transcription.isRunning(recording))
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .coordinateSpace(name: TextBoxHeight.space)
        }
        .environment(\.paneHeight, geometry.size.height)
        }
            if !isActive && audio.exists {
                VStack(spacing: 0) {
                    Divider()
                    // A new player per meeting: switching meetings stops the audio of the previous one.
                    AudioPlayerView(recording: recording)
                        .id(recording.id)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 16)
                }
                // One shade lighter than the window, in light and dark mode.
                .background(Color.white.opacity(0.06))
            }
        }
        .toolbar {
            if !isActive {
                ToolbarItem(placement: .principal) {
                    Picker("Weergave", selection: $selectedTab) {
                        ForEach(DetailTab.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    linkSheet.isShown = true
                } label: {
                    Label("Koppel aan agenda", systemImage: "calendar.badge.plus")
                }
                .help("Koppel aan agenda: neem titel en deelnemers over van een afspraak")
                .disabled(isActive)
                .sheet(isPresented: $linkSheet.isShown) {
                    LinkMeetingDialog(metadata: metadata, linking: linking)
                }
            }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    NSWorkspace.shared.activateFileViewerSelecting([recording.folder])
                } label: {
                    Label("Toon in Finder", systemImage: "folder")
                }
                .help("Toon in Finder")
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Teams-call", text: $titleEditor.title)
                .textFieldStyle(.plain)
                .font(.largeTitle.bold())
                .focused($isTitleFocused)
                .onSubmit(saveTitle)
                .onChange(of: isTitleFocused) { _, isFocused in if !isFocused { saveTitle() } }
                // Also when you go to another meeting while typing.
                .onDisappear(perform: saveTitle)
                // Linking a calendar meeting can change the title.
                .onChange(of: metadata.title) { _, title in titleEditor.title = title ?? "" }
            HStack(spacing: 16) {
                Label(metadata.startedAt.formatted(date: .complete, time: .omitted), systemImage: "calendar")
                Label(timeRange, systemImage: "clock")
                Label(RecordingFormat.duration(metadata, isActive: isActive), systemImage: "hourglass")
                Label(metadata.isAdHoc ? String(localized: "Ad-hoc call") : String(localized: "Geplande meeting"), systemImage: metadata.isAdHoc ? "phone" : "calendar.badge.clock")
            }
            .foregroundStyle(.secondary)
        }
    }

    private func saveTitle() {
        guard titleEditor.title != metadata.title ?? "" else { return }
        onRename(titleEditor.title)
    }

    private var timeRange: String {
        let start = metadata.startedAt.formatted(date: .omitted, time: .shortened)
        guard let end = metadata.endedAt else { return start }
        return "\(start) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    /// The text of the calendar invitation, when the recording is linked to one.
    @ViewBuilder
    private var invitation: some View {
        if let text = metadata.invitationText {
            DetailSection(title: "Beschrijving") {
                InvitationTextView(text: text)
            }
        }
    }

    /// Who was there (from the transcript) and who was invited (from the calendar): they can differ.
    private var participants: some View {
        let transcript = transcription.revision >= 0 ? transcription.transcript(for: recording) : nil
        let names = transcription.speakerNames(for: recording, transcript: transcript)
        let present = transcript?.speakingTime(names: names) ?? []
        // Without a transcript, the names that are known already: you, and the other person of a 1:1 call.
        let known = present.isEmpty ? names.knownPeople : []
        return DetailSection(title: "Deelnemers") {
            VStack(alignment: .leading, spacing: 16) {
                if !known.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Aanwezig (\(known.count))").font(.subheadline.bold()).foregroundStyle(.secondary)
                        ForEach(known, id: \.self) { name in
                            ParticipantRow(participant: Participant(name: name), isOrganizer: false)
                        }
                    }
                }
                if !present.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Aanwezig (\(present.count))").font(.subheadline.bold()).foregroundStyle(.secondary)
                        ForEach(present, id: \.name) { speaker in
                            ParticipantRow(
                                participant: metadata.participants.first { $0.name == speaker.name } ?? Participant(name: speaker.name),
                                isOrganizer: false,
                                detail: String(localized: "Sprak \(RecordingFormat.speakingTime(speaker.seconds))")
                            )
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Uitgenodigd (\(metadata.participants.count))").font(.subheadline.bold()).foregroundStyle(.secondary)
                    if metadata.participants.isEmpty {
                        Text(metadata.isAdHoc ? String(localized: "Ad-hoc call: er is geen agenda-afspraak met deelnemers.") : String(localized: "Geen deelnemers bekend."))
                    } else {
                        InviteeList(organizer: metadata.organizer, invitees: metadata.invitees)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

}

final class TitleEditor: ObservableObject {
    @Published var title: String
    init(title: String) { self.title = title }
}

struct ParticipantRow: View {
    let participant: Participant
    let isOrganizer: Bool
    var detail: String?

    var body: some View {
        HStack(spacing: 10) {
            Text(initials)
                .font(.caption.bold())
                .frame(width: 28, height: 28)
                .background(Circle().fill(Color.accentColor.opacity(0.2)))
            VStack(alignment: .leading) {
                HStack {
                    Text(participant.name)
                    if isOrganizer {
                        Text("Organisator").font(.caption).foregroundStyle(.secondary)
                    } else if let response = participant.response {
                        ResponsePill(response: response)
                    }
                }
                if let email = participant.email {
                    Text(email).font(.caption).foregroundStyle(.secondary)
                }
                if let detail {
                    Text(detail).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private var initials: String {
        participant.name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }
}

/// The three views of a meeting.
enum DetailTab: String, CaseIterable, Identifiable {
    case details, transcript, summary

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .details: "Details"
        case .transcript: "Transcript"
        case .summary: "Samenvatting"
        }
    }
}

/// The transcript and summary box grows down to just above the player. It measures where its own top is
/// in the scrolling content, so nothing above it has to be counted by hand.
enum TextBoxHeight {
    static let space = "detailContent"
    /// The padding under the content.
    static let bottomPadding: CGFloat = 24
    static let minimum: CGFloat = 300

    static func max(pane: CGFloat, top: CGFloat) -> CGFloat {
        Swift.max(minimum, pane - top - bottomPadding)
    }
}

/// Where the box starts, kept between layout passes.
final class TextBoxTop: ObservableObject {
    @Published var value: CGFloat = 0
}

struct FitsPane: ViewModifier {
    @Environment(\.paneHeight) private var paneHeight
    @StateObject private var top = TextBoxTop()

    func body(content: Content) -> some View {
        content
            .frame(maxHeight: TextBoxHeight.max(pane: paneHeight, top: top.value))
            .background(GeometryReader { geometry in
                let minY = geometry.frame(in: .named(TextBoxHeight.space)).minY
                Color.clear
                    .onAppear { top.value = minY }
                    .onChange(of: minY) { _, newValue in top.value = newValue }
            })
    }
}

private struct PaneHeightKey: EnvironmentKey {
    static let defaultValue: CGFloat = 900
}

extension EnvironmentValues {
    var paneHeight: CGFloat {
        get { self[PaneHeightKey.self] }
        set { self[PaneHeightKey.self] = newValue }
    }
}
