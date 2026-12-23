import Foundation
import Testing
@testable import TeamsRecorderCore

struct CarriedOverNamesTests {
    private func transcript(_ parts: [(Int?, Double, Double)]) -> Transcript {
        Transcript(segments: parts.map { TranscriptSegment(speaker: .others, start: $0.1, end: $0.2, text: "Tekst", otherSpeaker: $0.0) },
                   engine: "test", language: "nl", createdAt: Date(timeIntervalSince1970: 0))
    }

    @Test func namesFollowTheVoiceWhenTheNumbersSwap() {
        let old = transcript([(1, 0, 10), (2, 10, 20)])
        let new = transcript([(2, 0, 9), (1, 9, 20)])
        #expect(SpeakerNames.carriedOver([1: "Sanne", 2: "Pieter"], from: old, to: new) == [2: "Sanne", 1: "Pieter"])
    }

    @Test func aMergedSpeakerGetsTheNameOfWhoSpokeMost() {
        let old = transcript([(1, 0, 10), (2, 10, 40)])
        let new = transcript([(1, 0, 40)])
        #expect(SpeakerNames.carriedOver([1: "Sanne", 2: "Pieter"], from: old, to: new) == [1: "Pieter"])
    }

    @Test func aNameWithoutASpeakerIsLeftOut() {
        #expect(SpeakerNames.carriedOver([1: "Sanne"], from: transcript([(1, 0, 10)]), to: transcript([(nil, 0, 10), (1, 50, 60)])).isEmpty)
    }
}
