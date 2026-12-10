import Foundation
import Testing
@testable import TeamsRecorderCore

struct TranscriptLanguagesTests {
    private let english = "I think you need to separate the conceptual idea of a data loader from the actual deployable service in Kubernetes, and then we can talk about the rest."
    private let dutch = "Ik denk dat we eerst de planning moeten bespreken, en daarna kijken we naar de nieuwe zoekfunctie die volgende week live gaat voor alle klanten."

    private func transcript(_ segments: [TranscriptSegment], tracks: [TrackTranscription]? = nil, language: String = "auto") -> Transcript {
        Transcript(segments: segments, engine: "whisper: large-v3", language: language, createdAt: Date(), tracks: tracks)
    }

    @Test func detectsTheLanguageFromTheTextWithoutTracks() {
        let result = transcript([TranscriptSegment(speaker: .others, start: 0, end: 1, text: english),
                                 TranscriptSegment(speaker: .me, start: 1, end: 2, text: dutch)]).languageTracks
        #expect(result.map(\.language) == ["en", "nl"])
    }

    @Test func aRecordedLanguageWins() {
        let result = transcript([TranscriptSegment(speaker: .others, start: 0, end: 1, text: english)],
                                tracks: [TrackTranscription(speaker: .others, language: "nl", model: "m")]).languageTracks
        #expect(result.map(\.language) == ["nl"])
    }

    @Test func aChosenLanguageCountsForEveryTrack() {
        let result = transcript([TranscriptSegment(speaker: .others, start: 0, end: 1, text: english)], language: "nl").languageTracks
        #expect(result.map(\.language) == ["nl"])
    }

    @Test func tooLittleTextGivesNoLanguage() {
        #expect(transcript([TranscriptSegment(speaker: .me, start: 0, end: 1, text: "ok thanks")]).languageTracks.isEmpty)
    }
}
