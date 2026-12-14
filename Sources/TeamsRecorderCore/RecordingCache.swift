import Foundation

/// Keeps what was read from disk per recording, so a view that redraws does not read it again.
/// Only found values are kept: a missing file is cheap to look for again.
public final class RecordingCache<Value> {
    private var values: [String: Value] = [:]

    public init() {}

    /// The kept value, or the loaded one, which is kept when it is not nil.
    public func value(for id: String, load: () -> Value?) -> Value? {
        if let value = values[id] { return value }
        let loaded = load()
        values[id] = loaded
        return loaded
    }

    /// Forget one recording, after its file changed or was removed.
    public func remove(_ id: String) {
        values[id] = nil
    }
}
