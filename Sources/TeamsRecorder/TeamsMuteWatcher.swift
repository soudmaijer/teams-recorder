import ApplicationServices
import Foundation
import os
import Synchronization
import TeamsRecorderCore

/// A lock-free flag the audio thread reads without blocking.
final class MuteFlag: Sendable {
    private let value = Atomic<Bool>(false)

    var isMuted: Bool { value.load(ordering: .relaxed) }

    func set(_ muted: Bool) { value.store(muted, ordering: .relaxed) }
}

/// Reads whether the user is muted in Teams, off the main and audio threads. The mute button is read ten times
/// a second, so the first words after unmuting are kept; it is searched for again every second or so.
/// Only a definite "muted" sets the flag: unknown and unrecognised record normally, so no own words are lost.
final class TeamsMuteWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TeamsMuteWatcher", qos: .utility)
    private let flag: MuteFlag
    private let onChange: @Sendable (ChannelUpdate) -> Void
    private var timer: DispatchSourceTimer?
    private var lastState = TeamsMuteState.unknown
    private var button: AXUIElement?
    private var lastSearch = Date.distantPast
    /// Searching walks the whole Teams window, so not on every reading.
    private static let searchInterval: TimeInterval = 1
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    init(flag: MuteFlag, onChange: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.flag = flag
        self.onChange = onChange
    }

    func start() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 0.1)
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
        flag.set(false)
        onChange(.muteState(.unknown))
    }

    /// Nil when there is nothing new to say until the next search. Runs on the queue.
    private func currentState() -> TeamsMuteState? {
        // Search regularly, also with a button at hand: Teams can replace it, and the old one may keep its last text.
        if Date().timeIntervalSince(lastSearch) >= Self.searchInterval {
            let found = TeamsWindowReader.findMuteState()
            button = found.button
            // Counted from the end of the search, so a slow Teams still leaves time for quick readings.
            lastSearch = Date()
            return found.state
        }
        return button.flatMap(TeamsWindowReader.muteState(of:))
    }

    /// Runs on the queue.
    private func check() {
        guard let state = currentState() else { return }
        flag.set(state == .muted)
        guard state != lastState else { return }
        lastState = state
        logger.notice("Teams mute state: \(String(describing: state))")
        onChange(.muteState(state))
    }
}
