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

/// Reads each second whether the user is muted in Teams, off the main and audio threads.
/// Only a definite "muted" sets the flag: unknown records normally, so no own words are lost.
final class TeamsMuteWatcher: @unchecked Sendable {
    private let queue = DispatchQueue(label: "TeamsMuteWatcher", qos: .utility)
    private let flag: MuteFlag
    private let onChange: @Sendable (ChannelUpdate) -> Void
    private var timer: DispatchSourceTimer?
    private var lastMuted = false
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "microphone")

    init(flag: MuteFlag, onChange: @escaping @Sendable (ChannelUpdate) -> Void) {
        self.flag = flag
        self.onChange = onChange
    }

    func start() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: 1)
        timer.setEventHandler { [weak self] in self?.check() }
        timer.resume()
        self.timer = timer
    }

    func stop() {
        timer?.cancel()
        timer = nil
        flag.set(false)
        onChange(.mutedInTeams(false))
    }

    /// Runs on the queue.
    private func check() {
        let muted = TeamsWindowReader.selfMuteState() == true
        flag.set(muted)
        guard muted != lastMuted else { return }
        lastMuted = muted
        logger.notice("Muted in Teams: \(muted)")
        onChange(.mutedInTeams(muted))
    }
}
