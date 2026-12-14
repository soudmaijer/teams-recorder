import Foundation
import OSLog
import TeamsRecorderCore

/// The app's error log for the UI: records errors and publishes the entries for the Foutlog tab.
@MainActor
final class ErrorLog: ObservableObject {
    static let shared = ErrorLog(store: ErrorLogStore())

    @Published private(set) var entries: [ErrorLogEntry]
    private let store: ErrorLogStore
    private let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "errors")

    init(store: ErrorLogStore) {
        self.store = store
        entries = store.entries
    }

    /// Translates the error, stores it and returns it for the screen that shows it.
    @discardableResult
    /// Translates the error and stores it. `log: false`, or a cancellation by the user, only translates.
    func record(_ error: Error, area: ErrorArea, fallbackTitle: String? = nil, context: String? = nil, log: Bool = true) -> AppError {
        let translated = AppError.from(error, area: area, fallbackTitle: fallbackTitle)
        let result = context.map(translated.with(context:)) ?? translated
        guard log, !AppError.isUserCancellation(error) else { return result }
        return record(result)
    }

    @discardableResult
    func record(_ error: AppError) -> AppError {
        store.record(error)
        entries = store.entries
        logger.notice("\(error.area.rawValue, privacy: .public): \(error.title, privacy: .public) (\(error.detail, privacy: .public))")
        return error
    }

    func clear() {
        store.clear()
        entries = []
    }
}
