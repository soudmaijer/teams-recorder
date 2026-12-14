import Foundation

/// Stores each recording in its own folder: `<root>/<yyyy-MM-dd_HH-mm-ss>/`.
public final class RecordingStore {
    public let root: URL
    private let fileManager = FileManager.default

    public static var defaultRoot: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TeamsRecorder/Recordings", isDirectory: true)
    }

    public init(root: URL = RecordingStore.defaultRoot) {
        self.root = root
    }

    public func createRecording(startedAt: Date) throws -> Recording {
        let baseName = Self.folderName(for: startedAt)
        var folder = root.appendingPathComponent(baseName, isDirectory: true)
        var suffix = 2
        while fileManager.fileExists(atPath: folder.path) {
            folder = root.appendingPathComponent("\(baseName)-\(suffix)", isDirectory: true)
            suffix += 1
        }
        try fileManager.createDirectory(at: folder, withIntermediateDirectories: true)

        let recording = Recording(folder: folder, metadata: RecordingMetadata(startedAt: startedAt))
        try save(recording)
        return recording
    }

    public func save(_ recording: Recording) throws {
        let data = try Self.encoder.encode(recording.metadata)
        try data.write(to: recording.folder.appendingPathComponent(RecordingFiles.metadata), options: .atomic)
    }

    /// Moves the recording folder to the Trash, so a mistake can still be undone in Finder.
    public func delete(_ recording: Recording) throws {
        try fileManager.trashItem(at: recording.folder, resultingItemURL: nil)
    }

    /// Total size in bytes of the audio tracks that still exist.
    public func audioSize(of recording: Recording) -> Int64 {
        recording.audioFiles.reduce(0) { total, file in
            let size = (try? fileManager.attributesOfItem(atPath: file.path)[.size] as? Int64) ?? 0
            return total + (size ?? 0)
        }
    }

    public func hasAudio(_ recording: Recording) -> Bool {
        recording.audioFiles.contains { fileManager.fileExists(atPath: $0.path) }
    }

    /// Moves only the audio tracks to the Trash: metadata, transcript and summary stay.
    public func deleteAudio(of recording: Recording) throws {
        for file in recording.audioFiles where fileManager.fileExists(atPath: file.path) {
            try fileManager.trashItem(at: file, resultingItemURL: nil)
        }
    }

    /// Writes the transcript as JSON (for the app) and as Markdown (for reading and summarizing).
    public func saveTranscript(_ transcript: Transcript, for recording: Recording, names: SpeakerNames = SpeakerNames()) throws {
        try Self.encoder.encode(transcript).write(to: recording.transcriptFile, options: .atomic)
        try Data(transcript.markdown(names: names).utf8).write(to: recording.transcriptMarkdownFile, options: .atomic)
    }

    public func loadTranscript(for recording: Recording) -> Transcript? {
        guard let data = try? Data(contentsOf: recording.transcriptFile) else { return nil }
        return try? Self.decoder.decode(Transcript.self, from: data)
    }

    public func saveSummary(_ summary: Summary, for recording: Recording) throws {
        try Self.encoder.encode(summary).write(to: recording.summaryFile, options: .atomic)
        try Data(summary.markdown.utf8).write(to: recording.summaryMarkdownFile, options: .atomic)
    }

    public func loadSummary(for recording: Recording) -> Summary? {
        guard let data = try? Data(contentsOf: recording.summaryFile) else { return nil }
        return try? Self.decoder.decode(Summary.self, from: data)
    }

    /// One recording by its id (its folder name), without reading the others. Nil when it is gone or unreadable.
    public func recording(withID id: String) -> Recording? {
        let folder = root.appendingPathComponent(id, isDirectory: true)
        guard let data = try? Data(contentsOf: folder.appendingPathComponent(RecordingFiles.metadata)),
              let metadata = try? Self.decoder.decode(RecordingMetadata.self, from: data)
        else { return nil }
        return Recording(folder: folder, metadata: metadata)
    }

    /// All recordings, newest first. Folders without readable metadata are skipped.
    public func list() -> [Recording] {
        let folders = (try? fileManager.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: .skipsHiddenFiles
        )) ?? []

        return folders
            .compactMap { folder in
                let metadataFile = folder.appendingPathComponent(RecordingFiles.metadata)
                guard let data = try? Data(contentsOf: metadataFile),
                      let metadata = try? Self.decoder.decode(RecordingMetadata.self, from: data)
                else { return nil }
                return Recording(folder: folder, metadata: metadata)
            }
            .sorted { $0.metadata.startedAt > $1.metadata.startedAt }
    }

    static func folderName(for date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return formatter.string(from: date)
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
