import SwiftUI
import TeamsRecorderCore

/// Main window: meetings grouped per day on the left, details of the selected meeting on the right.
struct RecordingsView: View {
    @ObservedObject var controller: RecordingController
    @ObservedObject var transcription: TranscriptionService
    @ObservedObject var summaries: SummaryService
    @ObservedObject var upcoming: UpcomingMeetingsStore
    @StateObject private var viewState = RecordingsViewState()
    static let upcomingLimit = 5

    private var sections: [RecordingSection] {
        RecordingSections.group(RecordingSections.filter(controller.recordings, query: viewState.searchText))
    }

    private var selectedRecording: Recording? {
        controller.recordings.first { $0.id == viewState.selectedID }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
            List(selection: $viewState.selectedID) {
                let upcomingMeetings = UpcomingMeetings.notRecorded(upcoming.meetings, recordings: controller.recordings)
                if !upcomingMeetings.isEmpty && viewState.searchText.isEmpty {
                    Section {
                        let shown = viewState.showsAllUpcoming ? upcomingMeetings : Array(upcomingMeetings.prefix(Self.upcomingLimit))
                        ForEach(shown, id: \.id) { meeting in
                            UpcomingMeetingRow(meeting: meeting).tag(meeting.id)
                        }
                        if upcomingMeetings.count > Self.upcomingLimit {
                            Button(viewState.showsAllUpcoming
                                   ? String(localized: "Minder tonen")
                                   : String(localized: "Toon alle \(upcomingMeetings.count)")) {
                                viewState.showsAllUpcoming.toggle()
                            }
                            .buttonStyle(.link)
                            .font(.caption)
                        }
                    } header: {
                        Text("Aankomend")
                    }
                }
                ForEach(sections) { section in
                    Section(section.title) {
                        ForEach(section.recordings) { recording in
                            RecordingListRow(recording: recording, isActive: recording.id == controller.activeRecording?.id)
                                .tag(recording.id)
                                .contextMenu {
                                    Button("Verwijderen…", role: .destructive) { viewState.recordingToDelete = recording }
                                        .disabled(recording.id == controller.activeRecording?.id)
                                }
                        }
                    }
                }
            }
            .confirmationDialog(
                String(localized: "\(viewState.recordingToDelete?.metadata.displayTitle ?? "") verwijderen?"),
                isPresented: Binding(get: { viewState.recordingToDelete != nil }, set: { if !$0 { viewState.recordingToDelete = nil } })
            ) {
                Button("Verwijderen", role: .destructive) {
                    if let recording = viewState.recordingToDelete {
                        if viewState.selectedID == recording.id { viewState.selectedID = nil }
                        controller.delete(recording)
                        transcription.forget(recording)
                        summaries.forget(recording)
                    }
                    viewState.recordingToDelete = nil
                }
            } message: {
                Text("De audio, het transcript en de samenvatting gaan naar de Prullenmand.")
            }
            .safeAreaInset(edge: .top) {
                if controller.isCallWithoutRecording {
                    // You stopped the recording, but the call goes on: record the rest after all.
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Call loopt, opname gestopt").font(.callout.bold())
                        Button("Deze call toch opnemen") { controller.recordCurrentCall() }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                }
            }
            .overlay {
                if controller.recordings.isEmpty {
                    ContentUnavailableView("Nog geen meetings", systemImage: "waveform", description: Text("Teams-calls worden automatisch opgenomen."))
                }
            }
                // Under the list, not over it: the sidebar's own background shows and nothing scrolls under it.
                HStack {
                    SettingsLink {
                        Label("Instellingen", systemImage: "gearshape")
                    }
                    .buttonStyle(.borderless)
                    Spacer()
                }
                .padding(12)
            }
            .navigationSplitViewColumnWidth(min: 260, ideal: 300)
        } detail: {
            if let meeting = upcoming.meeting(withID: viewState.selectedID) {
                UpcomingMeetingDetailView(meeting: meeting)
            } else if let recording = selectedRecording {
                RecordingDetailView(
                    recording: recording,
                    activeControls: recording.id == controller.activeRecording?.id
                        ? ActiveRecordingControls(stop: controller.stopRecordingByHand, discard: controller.discardRecording)
                        : nil,
                    channels: controller.channels,
                    store: controller.store,
                    transcription: transcription,
                    summaries: summaries,
                    onRename: { controller.rename(recording, to: $0) },
                    naming: SpeakerNaming(
                        setOthersName: { name in
                            controller.setOthersName(recording, to: name)
                            transcription.refreshNames(of: recording)
                        },
                        setSpeakerNames: { names in
                            controller.setSpeakerNames(recording, to: names)
                            transcription.refreshNames(of: recording)
                        }
                    ),
                    linking: MeetingLinking(
                        candidates: { await controller.calendarCandidates(for: recording) },
                        link: { meeting in
                            controller.link(recording, to: meeting)
                            transcription.refreshNames(of: recording)
                        }
                    )
                )
                .id(recording.id)
            } else {
                ContentUnavailableView("Kies een meeting", systemImage: "list.bullet.rectangle")
            }
        }
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Button {
                    controller.refreshRecordings()
                    upcoming.refresh()
                } label: {
                    Label("Verversen", systemImage: "arrow.clockwise")
                }
                .disabled(upcoming.isReading)
                .help("Meetings en agenda nu verversen")
            }
        }
        .navigationTitle("Meetings")
        .navigationSubtitle(String(localized: "\(controller.recordings.count) meetings"))
        .searchable(text: $viewState.searchText, placement: .toolbar, prompt: "Zoek op onderwerp of deelnemer")
        .frame(minWidth: 820, minHeight: 520)
        // The window toolbar has its own background with a hard edge that does not line up
        // with the floating sidebar; without it, the details run to the top of the window.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .onDisappear { upcoming.stopWatching() }
        .onAppear {
            upcoming.startWatching()
            controller.refreshRecordings()
            if viewState.selectedID == nil { viewState.selectedID = controller.recordings.first?.id }
        }
    }
}

/// View state lives in an ObservableObject: the Command Line Tools lack the SwiftUI macro plugin that `@State` needs.
final class RecordingsViewState: ObservableObject {
    /// More than `RecordingsView.upcomingLimit` meetings today: the rest stays folded until asked.
    @Published var showsAllUpcoming = false
    @Published var selectedID: String?
    @Published var searchText = ""
    @Published var recordingToDelete: Recording?
}

private struct RecordingListRow: View {
    let recording: Recording
    let isActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                if isActive {
                    Image(systemName: "record.circle.fill").foregroundStyle(.red)
                }
                Text(recording.metadata.displayTitle).font(.headline).lineLimit(1)
            }
            HStack(spacing: 10) {
                Text(recording.metadata.startedAt.formatted(date: .omitted, time: .shortened))
                Text(RecordingFormat.duration(recording.metadata, isActive: isActive))
                if recording.metadata.isAdHoc {
                    Text("Ad-hoc")
                }
                if !recording.metadata.participants.isEmpty {
                    Label("\(recording.metadata.participants.count)", systemImage: "person.2")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }
}

enum RecordingFormat {
    static func duration(_ metadata: RecordingMetadata, isActive: Bool) -> String {
        if isActive { return String(localized: "Opname loopt") }
        guard let duration = metadata.duration else { return String(localized: "Onbekende duur") }
        let units: Set<Duration.UnitsFormatStyle.Unit> = duration < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(duration).formatted(.units(allowed: units, width: .abbreviated))
    }

    /// "34 min" or "45 sec", for how long someone spoke.
    static func speakingTime(_ seconds: TimeInterval) -> String {
        let units: Set<Duration.UnitsFormatStyle.Unit> = seconds < 60 ? [.seconds] : [.hours, .minutes]
        return Duration.seconds(seconds.rounded()).formatted(.units(allowed: units, width: .abbreviated))
    }
}
