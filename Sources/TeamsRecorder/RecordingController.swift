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
    @Published private(set) var lastError: String?
    /// A Teams call runs, but you stopped its recording by hand: it is not recorded until you say so.
    @Published private(set) var isCallWithoutRecording = false

    let store: RecordingStore
    /// Device and loudness of the Teams audio and the microphone while a call is recorded.
    let channels = LiveChannels()
    private let calendar = CalendarLookup()
    private var stateMachine = CallStateMachine(endGracePeriod: 10)
    private var pollTimer: Timer?
    private var tapRecorder: TeamsAudioTapRecorder?
    private var microphoneRecorder: MicrophoneRecorder?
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
            report(String(localized: "Geen toegang tot de microfoon. Alleen het Teams-geluid wordt opgenomen."))
        }
        if !(await calendar.requestAccess()) {
            logger.warning("No calendar access, meetings get no subject or participants from the calendar")
        }
        // No prompt for Accessibility here: macOS forgets it after each update, and asking at every start is a nuisance.
        // Settings shows the status and asks when you click the button.
        Notifier.requestPermission()

        pollTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        logger.info("Watching Teams for calls")
    }

    func refreshRecordings() {
        recordings = store.list()
    }

    func rename(_ recording: Recording, to title: String) {
        var renamed = recording
        renamed.metadata.title = title.trimmingCharacters(in: .whitespaces)
        save(renamed)
        if activeRecording?.id == recording.id { activeRecording = renamed }
        refreshRecordings()
    }

    /// An empty name goes back to the suggestion (the only invitee, or the title of an ad-hoc call).
    func setOthersName(_ recording: Recording, to name: String) {
        var changed = recording
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        changed.metadata.othersName = trimmed.isEmpty ? nil : trimmed
        save(changed)
        refreshRecordings()
    }

    /// The name of a recognized other participant ("Spreker 2"). An empty name goes back to the number.
    func setSpeakerName(_ recording: Recording, number: Int, to name: String) {
        var changed = recording
        var names = changed.metadata.speakerNames ?? [:]
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        names[String(number)] = trimmed.isEmpty ? nil : trimmed
        changed.metadata.speakerNames = names.isEmpty ? nil : names
        save(changed)
        refreshRecordings()
    }

    private func poll() {
        let event = stateMachine.update(teamsUsesMicrophone: TeamsAudioProcesses.teamsUsesMicrophone(), at: Date())
        switch event {
        case .callStarted: startRecording()
        case .callEnded: stopRecording()
        case nil: fillTitleFromTeamsWindow()
        }
        isCallWithoutRecording = stateMachine.isInCall && activeRecording == nil
        logWindowTitleChange()
    }

    private func startRecording() {
        do {
            var recording = try store.createRecording(startedAt: Date())
            applyCalendarMeeting(to: &recording)

            let teamsProcesses = try TeamsAudioProcesses.current()
            logger.info("Call started, tapping \(teamsProcesses.count) Teams processes")

            channels.reset()
            let tap = TeamsAudioTapRecorder(onUpdate: channels.updater(for: \.teams))
            try tap.start(processObjectIDs: teamsProcesses.map(\.objectID), outputURL: recording.teamsAudioFile)
            tapRecorder = tap

            startMicrophone(outputURL: recording.microphoneAudioFile)
            activeRecording = recording
            lastError = nil
            refreshRecordings()
            Notifier.show(String(localized: "Opname gestart"), recording.metadata.displayTitle)
        } catch {
            report(String(localized: "Opname starten mislukt: \(error.localizedDescription)"))
            tapRecorder?.stop()
            tapRecorder = nil
        }
    }

    private func applyCalendarMeeting(to recording: inout Recording) {
        let startedAt = recording.metadata.startedAt
        guard let meeting = MeetingMatcher.bestMatch(for: startedAt, in: calendar.meetings(around: startedAt)) else {
            logger.info("No calendar meeting found, treating this as an ad-hoc call")
            recording.metadata.isAdHoc = true
            save(recording)
            return
        }
        recording.metadata.title = meeting.title
        recording.metadata.organizer = meeting.organizer
        recording.metadata.invitees = meeting.invitees
        save(recording)
        logger.info("Matched calendar meeting '\(meeting.title, privacy: .public)' with \(meeting.invitees.count) invitees")
    }

    private var lastLoggedWindowTitles: [String] = []

    /// Logs the Teams window titles when they change during a call: the data to recognize back-to-back calls.
    private func logWindowTitleChange() {
        guard stateMachine.isInCall else { lastLoggedWindowTitles = []; return }
        let titles = TeamsWindowReader.windowTitles()
        guard titles != lastLoggedWindowTitles else { return }
        lastLoggedWindowTitles = titles
        logger.notice("Teams windows during call: \(titles, privacy: .public)")
    }

    /// Ad-hoc calls have no calendar meeting: take the title from the Teams meeting window instead.
    private func fillTitleFromTeamsWindow() {
        guard var recording = activeRecording, recording.metadata.title == nil else { return }
        let windowTitles = TeamsWindowReader.windowTitles()
        guard let title = TeamsWindowTitle.meetingTitle(from: windowTitles) else { return }
        logger.info("Title from Teams window '\(title, privacy: .public)', windows: \(windowTitles, privacy: .public)")
        recording.metadata.title = title
        recording.metadata.callTitle = title
        save(recording)
        activeRecording = recording
        refreshRecordings()
    }

    private func startMicrophone(outputURL: URL) {
        let microphone = MicrophoneRecorder(onUpdate: channels.updater(for: \.microphone))
        do {
            try microphone.start(outputURL: outputURL)
            microphoneRecorder = microphone
        } catch {
            report(String(localized: "Microfoon opnemen mislukt: \(error.localizedDescription)"))
        }
    }

    /// Moves a finished recording to the Trash: audio, transcript and summary.
    func delete(_ recording: Recording) {
        guard recording.id != activeRecording?.id else { return }
        do {
            try store.delete(recording)
            logger.notice("Recording deleted by hand")
        } catch {
            report(String(localized: "Verwijderen van de opname mislukt: \(error.localizedDescription)"))
        }
        refreshRecordings()
    }

    /// Stops recording the current call before it ends. The next call is recorded again.
    func stopRecordingByHand() {
        logger.notice("Recording stopped by hand")
        stopRecording()
        isCallWithoutRecording = stateMachine.isInCall
    }

    /// Records the running call after all, after you stopped its recording by hand. Starts a new recording.
    func recordCurrentCall() {
        guard stateMachine.isInCall, activeRecording == nil else { return }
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
            logger.notice("Recording discarded by hand")
            isCallWithoutRecording = stateMachine.isInCall
            Notifier.show(String(localized: "Opname verwijderd"), recording.metadata.displayTitle)
        } catch {
            report(String(localized: "Verwijderen van de opname mislukt: \(error.localizedDescription)"))
        }
        refreshRecordings()
    }

    private func stopAudio() {
        tapRecorder?.stop()
        microphoneRecorder?.stop()
        tapRecorder = nil
        microphoneRecorder = nil
    }

    /// Also runs when the call ends after a stop by hand: then there is no active recording and nothing happens.
    private func stopRecording() {
        stopAudio()

        guard var recording = activeRecording else { return }
        recording.metadata.endedAt = Date()
        save(recording)
        logger.info("Call ended, saved \(recording.id)")
        let audioFiles = recording.audioFiles
        Task.detached(priority: .utility) { AudioTrimmer.trim(audioFiles) }
        Notifier.show(String(localized: "Opname opgeslagen"), "\(recording.metadata.displayTitle) · \(RecordingFormat.duration(recording.metadata, isActive: false))")
        activeRecording = nil
        refreshRecordings()
    }

    private func save(_ recording: Recording) {
        do {
            try store.save(recording)
        } catch {
            report(String(localized: "Opslaan van metadata mislukt: \(error.localizedDescription)"))
        }
    }

    private func report(_ message: String) {
        logger.error("\(message, privacy: .public)")
        lastError = message
    }
}
