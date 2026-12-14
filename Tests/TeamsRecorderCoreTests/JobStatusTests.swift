import Foundation
import Testing
@testable import TeamsRecorderCore

struct JobStatusTests {
    @Test func onlyARunningJobIsRunning() {
        let running = JobStatus<TranscriptionProgress>.running(TranscriptionProgress())
        let failed = JobStatus<TranscriptionProgress>.failed(AppError(area: .transcription, title: "Mislukt"))

        #expect(running.isRunning)
        #expect(!failed.isRunning)
    }

    @Test func progressIsOnlyThereWhileRunning() {
        let progress = SummaryProgress()

        #expect(JobStatus<SummaryProgress>.running(progress).progress == progress)
        #expect(JobStatus<SummaryProgress>.failed(AppError(area: .summary, title: "Mislukt")).progress == nil)
    }
}
