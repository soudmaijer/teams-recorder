import Foundation

/// What a channel of a running recording is doing: which device, and how loud.
struct ChannelState: Equatable {
    var deviceName: String?
    var sampleRate: Double?
    /// 0 (silence) to 1 (full scale).
    var level: Float = 0
    /// The user is muted in Teams, so this channel records silence.
    var isMutedInTeams = false
}

/// A message from a recorder about its channel. Sent from audio threads.
enum ChannelUpdate: Sendable {
    case device(name: String, sampleRate: Double)
    case level(Float)
    case mutedInTeams(Bool)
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
                case let .level(level):
                    self[keyPath: keyPath].level = level
                case let .mutedInTeams(muted):
                    self[keyPath: keyPath].isMutedInTeams = muted
                }
            }
        }
    }
}
