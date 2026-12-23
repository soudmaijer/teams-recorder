import Foundation

/// Starts and stops the recorders of a call, off the main thread: opening the audio devices takes seconds,
/// and the app must keep reacting meanwhile. Everything runs in order on one queue, so a stop
/// that comes during a start waits for it, and the next call starts after the stop.
final class CallAudio: @unchecked Sendable {
    struct Files: Sendable {
        let teams: URL
        let microphone: URL
    }

    enum StartResult: Sendable {
        /// Both tracks, or only the Teams audio when `microphoneError` is set.
        case started(microphoneError: Error?)
        case failed(Error)
    }

    private let queue = DispatchQueue(label: "CallAudio", qos: .userInitiated)
    // Only used on the queue.
    private var tap: TeamsAudioTapRecorder?
    private var microphone: MicrophoneRecorder?
    private var muteWatcher: TeamsMuteWatcher?
    private let onTeams: @Sendable (ChannelUpdate) -> Void
    private let onMicrophone: @Sendable (ChannelUpdate) -> Void

    init(onTeams: @escaping @Sendable (ChannelUpdate) -> Void, onMicrophone: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.onTeams = onTeams
        self.onMicrophone = onMicrophone
    }

    func start(_ files: Files) async -> StartResult {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: self.startOnQueue(files)) }
        }
    }

    func stop() async {
        await withCheckedContinuation { continuation in
            queue.async {
                self.stopOnQueue()
                continuation.resume()
            }
        }
    }

    /// For quitting: returns once the files are closed.
    func stopAndWait() {
        queue.sync { stopOnQueue() }
    }

    private func startOnQueue(_ files: Files) -> StartResult {
        // One start for both tracks: each fills the time its device needs with silence.
        let startedAt = Date()
        let tap = TeamsAudioTapRecorder(onUpdate: onTeams)
        do {
            try tap.start(processObjectIDs: try TeamsAudioProcesses.current().map(\.objectID), outputURL: files.teams, startedAt: startedAt)
        } catch {
            tap.stop()
            return .failed(error)
        }
        self.tap = tap

        let microphone: MicrophoneRecorder
        do {
            microphone = try MicrophoneRecorder(outputURL: files.microphone, startedAt: startedAt, onUpdate: onMicrophone)
        } catch {
            return .started(microphoneError: error)
        }
        microphone.start()
        self.microphone = microphone
        let watcher = TeamsMuteWatcher(flag: microphone.muteFlag, onChange: onMicrophone)
        watcher.start()
        muteWatcher = watcher
        return .started(microphoneError: nil)
    }

    private func stopOnQueue() {
        tap?.stop()
        muteWatcher?.stop()
        microphone?.stop()
        tap = nil
        muteWatcher = nil
        microphone = nil
    }
}
