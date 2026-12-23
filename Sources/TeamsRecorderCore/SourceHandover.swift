import Foundation

/// Decides which microphone's audio goes into the file while switching devices.
///
/// The old microphone keeps recording while the new one starts, which takes up to a few seconds for
/// a Bluetooth headset. The new one takes over with its first buffer, so the switch leaves no gap.
public struct SourceHandover: Sendable {
    /// The source whose audio is written.
    public private(set) var active: Int?
    /// The source that takes over once it delivers audio.
    public private(set) var incoming: Int?

    public init() {}

    /// The next buffer of `source` takes over from the active source.
    public mutating func expect(_ source: Int) {
        incoming = source
    }

    /// The newest source did not deliver yet, even when the one before it still does.
    public var isWaiting: Bool { incoming != nil }

    public enum Decision: Equatable, Sendable {
        /// Write the buffer.
        case write
        /// Write the buffer: the first of this source. The previous one, if any, can stop.
        case tookOver(previous: Int?)
        /// Drop the buffer: it comes from a source that was replaced, or not yet expected.
        case drop
    }

    /// Call for every buffer, with the source it came from.
    public mutating func decide(for source: Int) -> Decision {
        if source == incoming {
            let previous = active
            active = source
            incoming = nil
            return .tookOver(previous: previous)
        }
        return source == active ? .write : .drop
    }
}
