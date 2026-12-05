import Foundation

/// Decides when a Teams call starts and ends, based on whether Teams uses the microphone.
/// A call ends only after the microphone has been idle for `endGracePeriod`,
/// so a short gap (for example switching devices) does not split the recording.
public struct CallStateMachine {
    public enum Event: Equatable {
        case callStarted
        case callEnded
    }

    public let endGracePeriod: TimeInterval
    public private(set) var isInCall = false
    private var lastActive: Date?

    public init(endGracePeriod: TimeInterval = 10) {
        self.endGracePeriod = endGracePeriod
    }

    public mutating func update(teamsUsesMicrophone: Bool, at now: Date) -> Event? {
        if teamsUsesMicrophone {
            lastActive = now
            guard !isInCall else { return nil }
            isInCall = true
            return .callStarted
        }

        guard isInCall, let lastActive, now.timeIntervalSince(lastActive) >= endGracePeriod else {
            return nil
        }
        isInCall = false
        return .callEnded
    }
}
