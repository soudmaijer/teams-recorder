import Foundation
import Testing
@testable import TeamsRecorderCore

struct SentenceJoiningTests {
    private func segment(_ text: String, _ start: TimeInterval, _ end: TimeInterval, _ speaker: Speaker = .others, other: Int? = nil) -> TranscriptSegment {
        TranscriptSegment(speaker: speaker, start: start, end: end, text: text, otherSpeaker: other)
    }

    @Test func joinsASentenceCutOverTwoSegments() {
        let joined = SentenceJoining.joined([segment("Dan stel ik voor dat we", 0, 2), segment("dit vrijdag uitrollen.", 2.3, 4)])
        #expect(joined.map(\.text) == ["Dan stel ik voor dat we dit vrijdag uitrollen."])
        #expect(joined[0].start == 0 && joined[0].end == 4)
    }

    @Test func keepsFinishedSentencesApart() {
        let segments = [segment("Mooi.", 0, 1), segment("Werkt dat ook?", 1.2, 2)]
        #expect(SentenceJoining.joined(segments).count == 2)
    }

    @Test func neverJoinsDifferentSpeakers() {
        #expect(SentenceJoining.joined([segment("Dus we", 0, 1), segment("gaan door.", 1.1, 2, .me)]).count == 2)
        #expect(SentenceJoining.joined([segment("Dus we", 0, 1, other: 1), segment("gaan door.", 1.1, 2, other: 2)]).count == 2)
    }

    @Test func keepsSegmentsApartAfterALongSilence() {
        #expect(SentenceJoining.joined([segment("Dus we", 0, 1), segment("gaan door.", 4, 5)]).count == 2)
    }

    @Test func stopsAtTheMaximumLength() {
        let long = String(repeating: "woord ", count: 70)
        #expect(SentenceJoining.joined([segment(long, 0, 30), segment(long, 30.5, 60)]).count == 2)
    }

    @Test func eachSpeakerGetsItsOwnColor() {
        #expect(SpeakerPalette.choice(for: segment("Hoi.", 0, 1, .me), numbered: true) == .me)
        #expect(SpeakerPalette.choice(for: segment("Hoi.", 0, 1), numbered: false) == .other(0))
        #expect(SpeakerPalette.choice(for: segment("Hoi.", 0, 1, other: 1), numbered: true) == .other(0))
        #expect(SpeakerPalette.choice(for: segment("Hoi.", 0, 1, other: 3), numbered: true) == .other(2))
    }

    @Test func aLineWithoutASpeakerAmongNumberedSpeakersIsUnknown() {
        let unnumbered = segment("Ja.", 0, 1)
        #expect(SpeakerPalette.choice(for: unnumbered, numbered: true) == .unknown)
        #expect(SpeakerNames(hasNumberedSpeakers: true).label(for: unnumbered) == "Onbekend")
        #expect(SpeakerNames(others: "Mark Jansen").label(for: unnumbered) == "Mark Jansen")
    }
}

struct SegmentTimingTests {
    private func segment(_ words: Int, _ start: TimeInterval, _ end: TimeInterval, _ speaker: Speaker = .me) -> TranscriptSegment {
        TranscriptSegment(speaker: speaker, start: start, end: end, text: Array(repeating: "woord", count: words).joined(separator: " ") + ".")
    }

    @Test func movesAStartThatBeganAtANoiseLongBefore() {
        let fixed = SegmentTiming.corrected([segment(20, 31.7, 755.5)])
        #expect(fixed[0].start == 747.5)
        #expect(fixed[0].end == 755.5)
    }

    @Test func keepsBelievableTimings() {
        let slow = segment(10, 0, 15)
        #expect(SegmentTiming.corrected([slow]) == [slow])
    }

    @Test func putsTheMovedSegmentInItsPlace() {
        let wrong = segment(20, 31.7, 755.5)
        let others = segment(10, 100, 104, .others)
        #expect(SegmentTiming.corrected([wrong, others]).map(\.speaker) == [.others, .me])
    }
}
