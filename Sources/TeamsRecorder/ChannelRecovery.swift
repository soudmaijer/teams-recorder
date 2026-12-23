import Foundation
import os

/// Keeps a recording channel running when the audio device changes or the audio stops.
///
/// macOS often reports one device change as several notices in a row, and the new device is not
/// ready at once. So a restart waits half a second after the last notice, and a failed restart is
/// tried again. A watchdog restarts the channel when no audio arrived for a few seconds.
final class ChannelRecovery: @unchecked Sendable {
    private static let settleDelay: TimeInterval = 0.5
    private static let retryDelay: TimeInterval = 1
    private static let maximumAttempts = 10
    /// No audio for this long means the channel does not record.
    static let stallSeconds: TimeInterval = 4

    private let queue: DispatchQueue
    private let logger: Logger
    private let channelName: String
    private let restart: () throws -> Void
    private let secondsWithoutAudio: () -> TimeInterval
    private let onGiveUp: () -> Void
    private var pending: DispatchWorkItem?
    private var watchdog: DispatchSourceTimer?
    private var attempts = 0
    private var gaveUp = false

    /// `restart` and `secondsWithoutAudio` run on `queue`.
    init(queue: DispatchQueue, logCategory: String, channelName: String, restart: @escaping () throws -> Void, secondsWithoutAudio: @escaping () -> TimeInterval, onGiveUp: @escaping () -> Void) {
        self.queue = queue
        self.logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: logCategory)
        self.channelName = channelName
        self.restart = restart
        self.secondsWithoutAudio = secondsWithoutAudio
        self.onGiveUp = onGiveUp
    }

    /// The first start: the same as a restart, but at once. Returns when it was tried.
    func startNow() {
        queue.sync { attemptRestart() }
    }

    func startWatching() {
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1, repeating: 1)
        timer.setEventHandler { [weak self] in self?.checkForStall() }
        timer.resume()
        watchdog = timer
    }

    func stopWatching() {
        watchdog?.cancel()
        watchdog = nil
        queue.sync {
            pending?.cancel()
            pending = nil
        }
    }

    /// Call on every device change notice. Can be called from any thread.
    func deviceChanged() {
        queue.async { [self] in
            attempts = 0
            gaveUp = false
            schedule(after: Self.settleDelay)
        }
    }

    /// Runs on the queue.
    private func checkForStall() {
        guard pending == nil, !gaveUp, secondsWithoutAudio() > Self.stallSeconds else { return }
        logger.notice("No audio for \(Int(Self.stallSeconds)) seconds, restarting")
        schedule(after: 0)
    }

    /// Runs on the queue.
    private func schedule(after delay: TimeInterval) {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.attemptRestart() }
        pending = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    /// Runs on the queue.
    private func attemptRestart() {
        pending = nil
        attempts += 1
        do {
            try restart()
            logger.notice("Started (attempt \(self.attempts))")
            attempts = 0
        } catch {
            logger.error("Start attempt \(self.attempts) failed: \(error.localizedDescription, privacy: .public)")
            if attempts < Self.maximumAttempts {
                schedule(after: Self.retryDelay)
            } else {
                gaveUp = true
                onGiveUp()
                let name = channelName
                DispatchQueue.main.async {
                    Notifier.show(String(localized: "Opname onderbroken"), String(localized: "\(name) wordt niet meer opgenomen. Stop en start de app om verder op te nemen."))
                }
            }
        }
    }
}
