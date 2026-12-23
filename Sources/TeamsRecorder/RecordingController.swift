import ApplicationServices
import AVFoundation
import EventKit
import Foundation
import OSLog
import TeamsRecorderCore

/// Watches Teams and records every call automatically.
@MainActor
final class RecordingController: ObservableObject {
    @Published private(set) var activeRecording: Recording?
    @Published private(set) var recordings: [Recording] = []
    @Published private(set) var lastError: AppError?
    /// A Teams call runs, but you stopped its recording by hand: it is not recorded until you say so.
    @Published private(set) var isCallWithoutRecording = false

    let store: RecordingStore
    /// Device and loudness of the Teams audio and the microphone while a call is recorded.
    let channels = LiveChannels()
    private let calendar = CalendarLookup()
    /// Reads the Outlook events around a call start through Microsoft Graph. Empty when not signed in.
    var outlookEvents: ((Date) async -> [GraphEvent])?
    /// The Outlook events of a window, to link a recording afterwards.
    var outlookEventsBetween: ((Date, Date) async -> [GraphEvent])?
    /// What is known so far about the meeting of the running recording; nil once decided.
    private var meetingResolution: MeetingResolutionState?
    private var stateMachine = CallStateMachine(endGracePeriod: 10)
    private var pollTimer: Timer?
    private var pollGate = PollGate()
    private var tapRecorder: TeamsAudioTapRecorder?
    private var microphoneRecorder: MicrophoneRecorder?
    private var muteWatcher: TeamsMuteWatcher?
    /// Failed starts in the running call. An audio device that is just changing often works a moment later.
    private var failedStarts = 0
    private static let maximumStarts = 5
    private var trimsRunning = 0

    /// A call runs or its audio is still being saved: the app must not restart for an update.
    var isBusy: Bool { activeRecording != nil || isCallWithoutRecording || trimsRunning > 0 }
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "recording")

    /// `watchForCalls` is false only when rendering screenshots with demo data.
    init(store: RecordingStore, watchForCalls: Bool = true) {
        self.store = store
        refreshRecordings()
        if watchForCalls {
            Task { await start() }
        }
    }

    /// Logs which permissions the app has at start, before it asks for any of them.
    /// Shows which permission macOS forgets after an update.
    private func logPermissions() {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio).rawValue
        let calendar = EKEventStore.authorizationStatus(for: .event).rawValue
        let accessibility = AXIsProcessTrusted()
        logger.notice("Version \(version, privacy: .public) at \(Bundle.main.bundlePath, privacy: .public): microphone=\(microphone) calendar=\(calendar) accessibility=\(accessibility)")
    }

    private func start() async {
        logPermissions()
        if !(await MicrophoneRecorder.requestPermission()) {
            report(AppError(area: .recording, title: String(localized: "Geen toegang tot de microfoon"),
                            fix: String(localized: "Alleen het Teams-geluid wordt opgenomen. Sta de microfoon toe in Systeeminstellingen › Privacy en beveiliging.")))
        }
        // No prompt for Accessibility here: macOS forgets it after each update, and asking at every start is a nuisance.
        // Settings shows the status and asks when you click the button.
        Notifier.requestPermission()

        // Before the calendar prompt: a call must be recorded while that prompt waits for an answer.
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        logger.info("Watching Teams for calls")
        if !(await calendar.requestAccess()) {
            logger.warning("No calendar access, meetings get no subject or participants from the calendar")
        }
    }

    /// Reads every recording from disk. Use after launch or when the folder may have changed outside the app.
    func refreshRecordings() {
        recordings = store.list()
    }

    /// Updates one recording in the list without reading the disk again.
    private func updateList(with recording: Recording) {
        recordings = RecordingList.upserting(recording, into: recordings)
    }

    private func removeFromList(_ recording: Recording) {
        recordings = RecordingList.removing(recording, from: recordings)
    }

    /// The calendar meetings a recording can be linked to afterwards: Outlook first, then the macOS calendar.
    func calendarCandidates(for recording: Recording) async -> [CalendarMeeting] {
        let metadata = recording.metadata
        let from = metadata.startedAt.addingTimeInterval(-MeetingMatcher.earlyJoinMargin)
        let to = metadata.endedAt ?? metadata.startedAt.addingTimeInterval(60)
        let outlook = GraphMeetingMatcher.meetings(from: await outlookEventsBetween?(from, to) ?? [])
        let mac = MeetingMatcher.candidates(fromMacCalendar: calendar.meetings(around: metadata.startedAt))
        let candidates = MeetingLink.candidates(outlook + mac, for: metadata)
        logger.info("Found \(candidates.count, privacy: .public) meetings to link")
        return candidates
    }

    /// Links a recording to a calendar meeting afterwards.
    func link(_ recording: Recording, to meeting: CalendarMeeting) {
        var linked = recording
        linked.metadata.link(to: meeting)
        save(linked)
        if activeRecording?.id == recording.id { activeRecording = linked }
        updateList(with: linked)
        logger.info("Linked a recording to a meeting with \(meeting.invitees.count, privacy: .public) invitees")
    }

    func rename(_ recording: Recording, to title: String) {
        // The title field also saves when it disappears, which is after the recording was deleted.
        guard var renamed = recordings.first(where: { $0.id == recording.id }) else { return }
        renamed.metadata.title = title.trimmingCharacters(in: .whitespaces)
        save(renamed)
        if activeRecording?.id == recording.id { activeRecording = renamed }
        updateList(with: renamed)
    }

    /// An empty name goes back to the suggestion (the only invitee, or the title of an ad-hoc call).
    func setOthersName(_ recording: Recording, to name: String) {
        var changed = recording
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        changed.metadata.othersName = trimmed.isEmpty ? nil : trimmed
        save(changed)
        if activeRecording?.id == recording.id { activeRecording = changed }
        updateList(with: changed)
    }

    /// The names of the recognized other participants ("Spreker 2"), all in one save.
    func setSpeakerNames(_ recording: Recording, to names: [Int: String]) {
        var changed = recording
        changed.metadata.setSpeakerNames(names)
        save(changed)
        if activeRecording?.id == recording.id { activeRecording = changed }
        updateList(with: changed)
    }

    /// Reads Core Audio and the Teams window off the main thread, then feeds the state machine here.
    /// A tick is skipped while the previous read still runs, so the state machine sees the readings in order.
    private func poll() {
        guard pollGate.tryStart() else { return }
        let request = teamsReadRequest()
        Task {
            let reading = await Task.detached(priority: .userInitiated) { TeamsReading.read(request) }.value
            handle(reading)
            pollGate.finish()
        }
    }

    /// The window is read only while the running recording still waits for its meeting or its title.
    private func teamsReadRequest() -> TeamsReadRequest {
        guard let metadata = activeRecording?.metadata else {
            return TeamsReadRequest(windowTitles: false, participantNames: false)
        }
        let needsTitle = metadata.isAdHoc && metadata.title == nil
        return TeamsReadRequest(windowTitles: meetingResolution != nil || needsTitle,
                                participantNames: meetingResolution == nil && needsTitle && metadata.invitees.isEmpty)
    }

    private func handle(_ reading: TeamsReading) {
        let event = stateMachine.update(teamsUsesMicrophone: reading.usesMicrophone, at: reading.readAt)
        switch event {
        case .callStarted:
            failedStarts = 0
            startRecording()
        case .callEnded:
            failedStarts = 0
            stopRecording()
        case nil:
            if activeRecording == nil, stateMachine.isInCall, (1..<Self.maximumStarts).contains(failedStarts) {
                logger.notice("Trying again to record the call")
                startRecording()
            } else {
                resolveMeetingOrFillTitle(reading)
            }
        }
        let callWithoutRecording = stateMachine.isInCall && activeRecording == nil
        // @Published fires on every assignment, so only assign a changed value.
        if isCallWithoutRecording != callWithoutRecording { isCallWithoutRecording = callWithoutRecording }
    }

    private func startRecording() {
        var created: Recording?
        do {
            var recording = try store.createRecording(startedAt: Date())
            created = recording
            startResolvingMeeting(for: &recording)
            created = recording

            let teamsProcesses = try TeamsAudioProcesses.current()
            logger.info("Call started, tapping \(teamsProcesses.count) Teams processes")

            channels.reset()
            let tap = TeamsAudioTapRecorder(onUpdate: channels.updater(for: \.teams))
            try tap.start(processObjectIDs: teamsProcesses.map(\.objectID), outputURL: recording.teamsAudioFile)
            tapRecorder = tap

            // Before the microphone starts: its error must stay visible.
            lastError = nil
            startMicrophone(outputURL: recording.microphoneAudioFile)
            activeRecording = recording
            failedStarts = 0
            updateList(with: recording)
            Notifier.show(String(localized: "Opname gestart"), recording.metadata.displayTitle)
        } catch {
            report(error, title: String(localized: "Opname starten mislukt"))
            failedStarts += 1
            if failedStarts == Self.maximumStarts {
                Notifier.show(String(localized: "Opname starten mislukt"), String(localized: "Deze call wordt niet opgenomen."))
            }
            meetingResolution = nil
            tapRecorder?.stop()
            tapRecorder = nil
            // Do not leave the empty recording createRecording made behind in the list.
            if let created {
                try? store.delete(created)
                removeFromList(created)
            }
            activeRecording = nil
        }
    }

    /// Starts finding the meeting of a new recording: the macOS calendar now, Outlook in the background.
    /// The recording counts as ad-hoc until `resolveMeeting` links it.
    private func startResolvingMeeting(for recording: inout Recording) {
        let startedAt = recording.metadata.startedAt
        recording.metadata.isAdHoc = true
        save(recording)
        meetingResolution = MeetingResolutionState(macCalendar: calendar.meetings(around: startedAt), outlook: outlookEvents == nil ? [] : nil)
        guard let outlookEvents else { return }
        let id = recording.id
        Task {
            let events = await outlookEvents(startedAt)
            guard activeRecording?.id == id, meetingResolution != nil else { return }
            meetingResolution?.outlook = GraphMeetingMatcher.meetings(from: events)
        }
    }

    private func resolveMeetingOrFillTitle(_ reading: TeamsReading) {
        if meetingResolution != nil {
            resolveMeeting(reading)
        } else {
            fillTitleFromTeamsWindow(reading)
        }
    }

    /// Links the recording to its meeting once enough is known: Outlook first, then the macOS calendar,
    /// both checked against the Teams title; otherwise it stays ad-hoc and takes its title from Teams.
    private func resolveMeeting(_ reading: TeamsReading) {
        // No window titles: the recording started after this reading was asked for. The next tick reads them.
        guard var recording = activeRecording, let state = meetingResolution, let windowTitles = reading.windowTitles else { return }
        let teamsTitle = TeamsWindowTitle.meetingTitle(from: windowTitles)
        let outcome = MeetingResolver.resolve(outlook: state.outlook, macCalendar: state.macCalendar,
                                              callStart: recording.metadata.startedAt, teamsTitle: teamsTitle, now: Date())
        switch outcome {
        case .wait:
            return
        case .adHoc:
            meetingResolution = nil
            logger.info("No calendar meeting matches, treating this as an ad-hoc call")
            fillTitleFromTeamsWindow(reading)
        case let .meeting(meeting, source):
            meetingResolution = nil
            // A title typed while waiting stays.
            if recording.metadata.title == nil { recording.metadata.title = meeting.title }
            recording.metadata.callTitle = teamsTitle
            recording.metadata.organizer = meeting.organizer
            recording.metadata.invitees = meeting.invitees
            recording.metadata.invitationText = meeting.notes
            recording.metadata.isAdHoc = false
            save(recording)
            activeRecording = recording
            updateList(with: recording)
            logger.info("Matched \(source.rawValue, privacy: .public) meeting with \(meeting.invitees.count, privacy: .public) invitees")
        }
    }

    /// Ad-hoc calls have no calendar meeting: take the title from the Teams meeting window instead.
    /// Waits a tick when the reading lacks the window titles or the participant names it needs.
    private func fillTitleFromTeamsWindow(_ reading: TeamsReading) {
        guard var recording = activeRecording, recording.metadata.isAdHoc, recording.metadata.title == nil,
              let windowTitles = reading.windowTitles,
              let title = TeamsWindowTitle.meetingTitle(from: windowTitles)
        else { return }
        let names = reading.participantNames
        if recording.metadata.invitees.isEmpty && names == nil { return }
        logger.info("Title from Teams window '\(title, privacy: .private)'")
        recording.metadata.title = title
        recording.metadata.callTitle = title
        // No calendar match, so take the attendees from the Teams video tiles when the call has others.
        if recording.metadata.invitees.isEmpty, let names {
            if !names.isEmpty {
                recording.metadata.invitees = names.map { Participant(name: $0) }
                logger.info("Participants from Teams window: \(names.count, privacy: .public)")
            }
        }
        save(recording)
        activeRecording = recording
        updateList(with: recording)
    }

    private func startMicrophone(outputURL: URL) {
        let microphone = MicrophoneRecorder(onUpdate: channels.updater(for: \.microphone))
        do {
            try microphone.start(outputURL: outputURL)
            microphoneRecorder = microphone
            let watcher = TeamsMuteWatcher(flag: microphone.muteFlag, onChange: channels.updater(for: \.microphone))
            watcher.start()
            muteWatcher = watcher
        } catch {
            report(error, title: String(localized: "Microfoon opnemen mislukt"))
            channels.microphone.hasFailed = true
            Notifier.show(String(localized: "Microfoon opnemen mislukt"), String(localized: "Alleen het Teams-geluid wordt opgenomen."))
        }
    }

    /// Moves a finished recording to the Trash: audio, transcript and summary.
    func delete(_ recording: Recording) {
        guard recording.id != activeRecording?.id else { return }
        do {
            try store.delete(recording)
            removeFromList(recording)
            logger.notice("Recording deleted by hand")
        } catch {
            report(error, title: String(localized: "Verwijderen van de opname mislukt"))
        }
    }

    /// Stops recording the current call before it ends. The next call is recorded again.
    func stopRecordingByHand() {
        logger.notice("Recording stopped by hand")
        stopRecording()
        isCallWithoutRecording = stateMachine.isInCall
    }

    /// Records the running call after all, after you stopped its recording by hand. Starts a new recording.
    func recordCurrentCall() {
        // Require the mic to be in use now, not just the 10 s grace window: do not record an ended call.
        guard stateMachine.isInCall, activeRecording == nil, TeamsAudioProcesses.teamsUsesMicrophone() else {
            isCallWithoutRecording = false
            return
        }
        logger.notice("Recording the current call again by hand")
        startRecording()
        isCallWithoutRecording = activeRecording == nil
    }

    /// Stops recording the current call and moves what was recorded so far to the Trash.
    func discardRecording() {
        guard let recording = activeRecording else { return }
        stopAudio()
        activeRecording = nil
        do {
            try store.delete(recording)
            removeFromList(recording)
            logger.notice("Recording discarded by hand")
            Notifier.show(String(localized: "Opname verwijderd"), recording.metadata.displayTitle)
        } catch {
            report(error, title: String(localized: "Verwijderen van de opname mislukt"))
        }
        isCallWithoutRecording = stateMachine.isInCall
    }

    /// Called once the audio of a finished recording is trimmed and ready to transcribe.
    var onRecordingSaved: ((Recording) -> Void)?

    private func stopAudio() {
        tapRecorder?.stop()
        muteWatcher?.stop()
        muteWatcher = nil
        microphoneRecorder?.stop()
        tapRecorder = nil
        microphoneRecorder = nil
    }

    /// Also runs when the call ends after a stop by hand: then there is no active recording and nothing happens.
    private func stopRecording() {
        meetingResolution = nil
        stopAudio()

        guard var recording = activeRecording else { return }
        recording.metadata.endedAt = Date()
        save(recording)
        logger.info("Call ended, saved \(recording.id)")
        let audioFiles = recording.audioFiles
        let onSaved = onRecordingSaved
        let id = recording.id, saved = recording
        trimsRunning += 1
        Task {
            await Task.detached(priority: .utility) { AudioTrimmer.trim(audioFiles) }.value
            // Read again: it can have been renamed or linked while the audio was trimmed.
            onSaved?(store.recording(withID: id) ?? saved)
            trimsRunning -= 1
        }
        Notifier.show(String(localized: "Opname opgeslagen"), "\(recording.metadata.displayTitle) · \(RecordingFormat.duration(recording.metadata, isActive: false))")
        activeRecording = nil
        updateList(with: recording)
    }

    /// Closes the running recording when the app quits. Trimming and transcribing would not finish in time.
    func finishBeforeQuit() {
        guard var recording = activeRecording else { return }
        stopAudio()
        recording.metadata.endedAt = Date()
        save(recording)
        activeRecording = nil
    }

    private func save(_ recording: Recording) {
        do {
            try store.save(recording)
        } catch {
            report(error, title: String(localized: "Opslaan van metadata mislukt"))
        }
    }

    private func report(_ error: Error, title: String) {
        lastError = ErrorLog.shared.record(error, area: .recording, fallbackTitle: title)
    }

    private func report(_ error: AppError) {
        lastError = ErrorLog.shared.record(error)
    }
}

/// The calendars to match a running recording against. `outlook` is nil until Graph has answered.
struct MeetingResolutionState {
    var macCalendar: [CalendarMeeting]
    var outlook: [CalendarMeeting]?
}
