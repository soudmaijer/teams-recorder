import Foundation

/// A transcription or summary that is running or waiting, for the overview in the menu bar.
public struct RunningJob: Hashable, Sendable {
    public enum Kind: Hashable, Sendable {
        case transcription
        case summary

        public var label: String {
            switch self {
            case .transcription: String(localized: "Transcriptie")
            case .summary: String(localized: "Samenvatting")
            }
        }
    }

    public let recordingID: String
    public let kind: Kind
    public let startedAt: Date
    public let progress: String
    /// 0 to 1, nil when not known.
    public let fraction: Double?
}

public enum RunningJobs {
    /// The running jobs: transcriptions first, each kind in the order it was started. Failed jobs are left out.
    public static func list(transcriptions: [String: JobStatus<TranscriptionProgress>],
                            summaries: [String: JobStatus<SummaryProgress>],
                            at now: Date) -> [RunningJob] {
        jobs(transcriptions, kind: .transcription, startedAt: \.startedAt, at: now)
            + jobs(summaries, kind: .summary, startedAt: \.startedAt, at: now)
    }

    /// Next to the icon in the menu bar: "Transcriptie 45%", with "+1" when another job runs or waits. Nil without jobs.
    /// Short, because macOS hides menu bar items that do not fit beside the notch.
    public static func menuBarText(_ jobs: [RunningJob]) -> String? {
        // Waiting jobs have no fraction, so a job that is under way goes first.
        guard let shown = jobs.first(where: { $0.fraction != nil }) ?? jobs.first else { return nil }
        let progress = shown.fraction.map { " \(Int(($0 * 100).rounded()))%" } ?? "…"
        return shown.kind.label + progress + (jobs.count > 1 ? " +\(jobs.count - 1)" : "")
    }

    private static func jobs<Progress>(_ status: [String: JobStatus<Progress>], kind: RunningJob.Kind,
                                       startedAt: KeyPath<Progress, Date>, at now: Date) -> [RunningJob] {
        status.compactMap { id, status in
            status.progress.map { RunningJob(recordingID: id, kind: kind, startedAt: $0[keyPath: startedAt], progress: $0.text(at: now), fraction: $0.fraction) }
        }
        .sorted { ($0.startedAt, $0.recordingID) < ($1.startedAt, $1.recordingID) }
    }
}
