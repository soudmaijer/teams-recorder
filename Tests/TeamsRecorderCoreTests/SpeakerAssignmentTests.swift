import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerAssignmentTests {
    let segments = [
        RawSegment(start: 0, end: 3.5, text: "Goedemorgen."),
        RawSegment(start: 3.7, end: 7.2, text: "Ja prima."),
        RawSegment(start: 7.4, end: 10, text: "Mooi."),
    ]

    @Test func numbersSpeakersByWhoSpeaksFirst() {
        let turns = [
            SpeakerTurn(start: 0, end: 3.6, speaker: "S2"),
            SpeakerTurn(start: 3.6, end: 7.3, speaker: "S1"),
            SpeakerTurn(start: 7.3, end: 10, speaker: "S2"),
        ]
        #expect(SpeakerAssignment.numbered(segments, turns: turns) == [1, 2, 1])
    }

    @Test func theLargestOverlapWins() {
        // The first segment overlaps A for 1 s and B for 2.5 s: it goes to B.
        let turns = [SpeakerTurn(start: 0, end: 1, speaker: "A"), SpeakerTurn(start: 1, end: 7.3, speaker: "B"),
                     SpeakerTurn(start: 7.3, end: 10, speaker: "A")]
        #expect(SpeakerAssignment.numbered(segments, turns: turns) == [1, 1, 2])
    }

    @Test func oneSpeakerLeavesTheSegmentsUnnumbered() {
        let turns = [SpeakerTurn(start: 0, end: 10, speaker: "S1")]
        #expect(SpeakerAssignment.numbered(segments, turns: turns) == [nil, nil, nil])
    }

    @Test func segmentWithoutATurnStaysUnnumbered() {
        let turns = [SpeakerTurn(start: 0, end: 3.6, speaker: "S1"), SpeakerTurn(start: 7.3, end: 10, speaker: "S2")]
        #expect(SpeakerAssignment.numbered(segments, turns: turns) == [1, nil, 2])
    }

    @Test func numberedSpeakersGetLabelsAndNames() {
        let merged = TranscriptMerger.merge(others: segments, me: [], otherSpeakers: [1, 2, 1])
        let transcript = Transcript(segments: merged, engine: "", language: "nl", createdAt: Date())
        #expect(transcript.otherSpeakerNumbers == [1, 2])

        let names = SpeakerNames(numbered: [2: "Jarno"])
        #expect(transcript.compactLines(names: names) == [
            "[00:00] Spreker 1: Goedemorgen.", "[00:03] Jarno: Ja prima.", "[00:07] Spreker 1: Mooi.",
        ])
    }

    @Test func speakerNamesAreStoredWithTheMeeting() throws {
        var metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0))
        metadata.speakerNames = ["2": "Jarno"]
        let decoded = try JSONDecoder().decode(RecordingMetadata.self, from: JSONEncoder().encode(metadata))
        #expect(SpeakerNames.forMeeting(decoded, myName: nil).label(forOther: 2) == "Jarno")
        #expect(SpeakerNames.forMeeting(decoded, myName: nil).label(forOther: 1) == "Spreker 1")
    }

    @Test func oldTranscriptsWithoutSpeakerNumbersStillLoad() throws {
        let json = #"{"speaker":"others","start":0,"end":1,"text":"Hoi."}"#
        let segment = try JSONDecoder().decode(TranscriptSegment.self, from: Data(json.utf8))
        #expect(segment.otherSpeaker == nil)
    }
}
