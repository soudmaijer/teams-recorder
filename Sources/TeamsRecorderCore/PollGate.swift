/// Lets one poll run at a time: a tick that comes while the previous read still runs is skipped.
public struct PollGate: Sendable {
    public private(set) var isRunning = false

    public init() {}

    /// True when the poll may start; it then counts as running until `finish()`.
    public mutating func tryStart() -> Bool {
        guard !isRunning else { return false }
        isRunning = true
        return true
    }

    public mutating func finish() {
        isRunning = false
    }
}
