import Foundation

/// Keeps an in-memory recordings list in the order of `RecordingStore.list()` (newest first)
/// without reading every metadata file again.
public enum RecordingList {
    /// Replaces the recording with the same id, or inserts it when it is new.
    public static func upserting(_ recording: Recording, into recordings: [Recording]) -> [Recording] {
        var result = recordings.filter { $0.id != recording.id }
        let index = result.firstIndex { $0.metadata.startedAt <= recording.metadata.startedAt } ?? result.count
        result.insert(recording, at: index)
        return result
    }

    public static func removing(_ recording: Recording, from recordings: [Recording]) -> [Recording] {
        recordings.filter { $0.id != recording.id }
    }
}
