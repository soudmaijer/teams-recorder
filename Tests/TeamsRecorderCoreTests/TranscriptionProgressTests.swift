import Foundation
import Testing
@testable import TeamsRecorderCore

struct TranscriptionProgressTests {
    let start = Date(timeIntervalSince1970: 0)

    @Test func bothTracksMakeOneBar() {
        #expect(TranscriptionProgress(phase: .transcribing(fraction: 0.5), speaker: .others).fraction == 0.25)
        #expect(TranscriptionProgress(phase: .transcribing(fraction: 0.5), speaker: .me).fraction == 0.75)
        #expect(TranscriptionProgress(phase: .transcribing(fraction: nil), speaker: .me).fraction == nil)
    }

    @Test func textShowsTrackPhaseAndElapsedTime() {
        let progress = TranscriptionProgress(phase: .transcribing(fraction: 0.454), speaker: .others, startedAt: start)
        // The percentage is over both tracks, like the bar: 45% of the first track is 23% in total.
        #expect(progress.text(at: start + 72) == "Anderen (1 van 2) · Transcriberen… 23% · 1:12")
        #expect(TranscriptionProgress(phase: .transcribing(fraction: 0.5), speaker: .me, startedAt: start).text(at: start) == "Ik (2 van 2) · Transcriberen… 75% · 0:00")
        #expect(TranscriptionProgress(phase: .queued, startedAt: start).text(at: start + 5) == "In de wachtrij")
    }

    @Test func readsWhisperProgressLines() {
        #expect(WhisperProgress.fraction(fromLine: "whisper_print_progress_callback: progress =  45%") == 0.45)
        #expect(WhisperProgress.fraction(fromLine: "whisper_init_from_file: loading model") == nil)
    }
}
