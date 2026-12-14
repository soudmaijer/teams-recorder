import Foundation

/// What a background job (transcribing, summarizing) is showing for one recording.
public protocol JobProgress: Equatable, Sendable {
    /// For a progress bar; nil when the engine does not report it.
    var fraction: Double? { get }
    func text(at now: Date) -> String
}

/// A job that is running or has failed. A recording without a status has no job.
public enum JobStatus<Progress: JobProgress>: Equatable, Sendable {
    case running(Progress)
    case failed(AppError)

    public var isRunning: Bool {
        if case .running = self { true } else { false }
    }

    /// The progress while running, nil after a failure.
    public var progress: Progress? {
        if case .running(let progress) = self { progress } else { nil }
    }
}

extension TranscriptionProgress: JobProgress {}
extension SummaryProgress: JobProgress {}
