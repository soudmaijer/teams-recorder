import Foundation
import Testing
@testable import TeamsRecorderCore

struct RunningJobsTests {
    let start = Date(timeIntervalSince1970: 1_000)

    @Test func listsTranscriptionsBeforeSummariesInStartOrder() {
        let jobs = RunningJobs.list(
            transcriptions: [
                "b": .running(TranscriptionProgress(startedAt: start.addingTimeInterval(10))),
                "a": .running(TranscriptionProgress(phase: .preparing, startedAt: start)),
            ],
            summaries: ["c": .running(SummaryProgress(startedAt: start.addingTimeInterval(-60)))],
            at: start.addingTimeInterval(30))

        #expect(jobs.map(\.recordingID) == ["a", "b", "c"])
        #expect(jobs.map(\.kind) == [.transcription, .transcription, .summary])
    }

    @Test func leavesFailedJobsOut() {
        let jobs = RunningJobs.list(
            transcriptions: ["a": .failed(AppError(area: .transcription, title: "Mislukt"))],
            summaries: ["b": .failed(AppError(area: .summary, title: "Mislukt"))],
            at: start)

        #expect(jobs.isEmpty)
    }

    @Test func theMenuBarShowsTheJobUnderWayAndHowManyMore() {
        let half = TranscriptionProgress(phase: .transcribing(fraction: 0.9), speaker: .others, startedAt: start)
        let waiting = TranscriptionProgress(startedAt: start.addingTimeInterval(-5))
        let busy = RunningJobs.list(transcriptions: ["a": .running(waiting), "b": .running(half)], summaries: [:], at: start)
        #expect(RunningJobs.menuBarText(busy)?.hasSuffix(" 45% +1") == true)
        let summary = RunningJobs.list(transcriptions: [:], summaries: ["c": .running(SummaryProgress(startedAt: start))], at: start)
        #expect(RunningJobs.menuBarText(summary)?.hasSuffix("…") == true)
        #expect(RunningJobs.menuBarText([]) == nil)
    }

    @Test func showsTheProgressText() {
        let progress = TranscriptionProgress(startedAt: start)
        let jobs = RunningJobs.list(transcriptions: ["a": .running(progress)], summaries: [:], at: start.addingTimeInterval(5))

        #expect(jobs.first?.progress == progress.text(at: start.addingTimeInterval(5)))
    }
}
