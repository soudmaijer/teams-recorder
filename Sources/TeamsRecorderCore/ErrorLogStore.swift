import Foundation

/// One line in the error log. Holds no meeting titles, names, transcript text, prompts, keys or response bodies.
public struct ErrorLogEntry: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let area: ErrorArea
    public let title: String
    public let fix: String?
    /// Redacted technical detail.
    public let detail: String

    public init(id: UUID = UUID(), date: Date, error: AppError) {
        self.id = id
        self.date = date
        area = error.area
        title = error.title
        fix = error.fix
        detail = error.detail
    }

    /// The entry as an error, for the shared error view.
    public var appError: AppError { AppError(area: area, title: title, fix: fix, detail: detail) }

    /// One block per entry for "Kopieer alles".
    public func copyText(dateText: String) -> String {
        "\(dateText) [\(area.label)] " + [title, fix, detail.isEmpty ? nil : detail].compactMap { $0 }.joined(separator: "\n")
    }
}

/// The error log: a JSON file in Application Support with the newest 200 entries. Thread safe.
public final class ErrorLogStore: @unchecked Sendable {
    public static let maximumEntries = 200

    public static var defaultFile: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TeamsRecorder/errors.json")
    }

    private let file: URL?
    private let lock = NSLock()
    private var stored: [ErrorLogEntry]

    /// Without a file the log lives in memory only (screenshots, tests).
    public init(file: URL? = ErrorLogStore.defaultFile) {
        self.file = file
        stored = file.flatMap { try? Data(contentsOf: $0) }
            .flatMap { try? Self.decoder.decode([ErrorLogEntry].self, from: $0) } ?? []
    }

    /// Newest first.
    public var entries: [ErrorLogEntry] {
        lock.lock(); defer { lock.unlock() }
        return stored
    }

    @discardableResult
    public func record(_ error: AppError, at date: Date = Date()) -> ErrorLogEntry {
        let entry = ErrorLogEntry(date: date, error: error)
        lock.lock()
        stored.insert(entry, at: 0)
        if stored.count > Self.maximumEntries { stored.removeLast(stored.count - Self.maximumEntries) }
        let snapshot = stored
        save(snapshot)
        lock.unlock()
        return entry
    }

    public func clear() {
        lock.lock()
        stored = []
        save([])
        lock.unlock()
    }

    private func save(_ entries: [ErrorLogEntry]) {
        guard let file else { return }
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? Self.encoder.encode(entries).write(to: file, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
