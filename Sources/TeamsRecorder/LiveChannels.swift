import Foundation
import TeamsRecorderCore

/// What a channel of a running recording is doing: which device, and how loud.
struct ChannelState: Equatable {
    var deviceName: String?
    var sampleRate: Double?
    /// 0 (silence) to 1 (full scale).
    var level: Float = 0
    /// The user's mute state in Teams. While muted, this channel records silence.
    var teamsMute = TeamsMuteState.unknown
    /// The channel could not start or restart: nothing of it is recorded.
    var hasFailed = false

    /// The device, or why there is none.
    var deviceLabel: String {
        if hasFailed { return String(localized: "Wordt niet opgenomen") }
        return deviceName ?? String(localized: "Wacht op audio…")
    }
}

/// A message from a recorder about its channel. Sent from audio threads.
enum ChannelUpdate: Sendable {
    case device(name: String, sampleRate: Double)
    case level(Float)
    case muteState(TeamsMuteState)
    /// Every attempt to start or restart the channel failed.
    case failed
}

/// The channels of the running recording, for the meters in the detail view.
@MainActor
final class LiveChannels: ObservableObject {
    @Published var teams = ChannelState()
    @Published var microphone = ChannelState()

    func reset() {
        teams = ChannelState()
        microphone = ChannelState()
    }

    /// A callback for a recorder, which may call it from any thread.
    nonisolated func updater(for keyPath: ReferenceWritableKeyPath<LiveChannels, ChannelState> & Sendable) -> @Sendable (ChannelUpdate) -> Void {
        { [weak self] update in
            Task { @MainActor in
                guard let self else { return }
                switch update {
                case let .device(name, sampleRate):
                    self[keyPath: keyPath].deviceName = name
                    self[keyPath: keyPath].sampleRate = sampleRate
                    self[keyPath: keyPath].hasFailed = false
                case let .level(level):
                    self[keyPath: keyPath].level = level
                case let .muteState(state):
                    self[keyPath: keyPath].teamsMute = state
                case .failed:
                    self[keyPath: keyPath].hasFailed = true
                    self[keyPath: keyPath].level = 0
                }
            }
        }
    }
}
