import Foundation
import Testing
@testable import TeamsRecorderCore

struct TranscriptTests {
    @Test func mergesTracksByStartTime() {
        let others = [RawSegment(start: 0, end: 2, text: " Goedemorgen allemaal."), RawSegment(start: 5, end: 7, text: "Prima.")]
        let me = [RawSegment(start: 3, end: 4, text: "Hoi!")]

        let merged = TranscriptMerger.merge(others: others, me: me)

        #expect(merged.map(\.speaker) == [.others, .me, .others])
        #expect(merged.map(\.text) == ["Goedemorgen allemaal.", "Hoi!", "Prima."])
    }

    @Test func dropsEmptyAndNonSpeechSegments() {
        let others = [
            RawSegment(start: 0, end: 1, text: " [BLANK_AUDIO]"),
            RawSegment(start: 1, end: 2, text: "(muziek)"),
            RawSegment(start: 2, end: 3, text: "  "),
            RawSegment(start: 3, end: 4, text: "***"),
            RawSegment(start: 4, end: 5, text: "..."),
            RawSegment(start: 5, end: 6, text: "- -"),
            RawSegment(start: 6, end: 7, text: "[Jan] zei dat (gisteren)"),
        ]
        #expect(TranscriptMerger.merge(others: others, me: []).map(\.text) == ["[Jan] zei dat (gisteren)"])
    }

    @Test func rendersMarkdownWithTimestampsAndSpeakers() {
        let transcript = Transcript(
            segments: [
                TranscriptSegment(speaker: .others, start: 65, end: 70, text: "Zullen we beginnen?"),
                TranscriptSegment(speaker: .me, start: 3725, end: 3730, text: "Ja."),
            ],
            engine: "Lokaal: small", language: "nl", createdAt: Date()
        )
        #expect(transcript.markdown == "[01:05] **Anderen:** Zullen we beginnen?\n\n[1:02:05] **Ik:** Ja.")
    }

    @Test func shiftsSegmentByChunkOffset() {
        #expect(RawSegment(start: 1, end: 2, text: "x").shifted(by: 300) == RawSegment(start: 301, end: 302, text: "x"))
    }
}

struct TranscriptionResponseParserTests {
    @Test func parsesWhisperCppJSON() throws {
        let json = #"{"transcription":[{"timestamps":{"from":"00:00:00,000","to":"00:00:02,500"},"offsets":{"from":0,"to":2500},"text":" Hallo."}]}"#
        let segments = try TranscriptionResponseParser.parseWhisperCpp(Data(json.utf8))
        #expect(segments == [RawSegment(start: 0, end: 2.5, text: " Hallo.")])
    }

    @Test func parsesOpenAIVerboseJSONSegments() throws {
        let json = #"{"text":"Hallo. Hoe gaat het?","segments":[{"id":0,"start":0.0,"end":1.2,"text":"Hallo."},{"id":1,"start":1.2,"end":3.0,"text":"Hoe gaat het?"}]}"#
        let segments = try TranscriptionResponseParser.parseOpenAI(Data(json.utf8), chunkDuration: 300)
        #expect(segments.map(\.text) == ["Hallo.", "Hoe gaat het?"])
        #expect(segments[1].start == 1.2)
    }

    @Test func withoutSegmentsTheTextStaysAtTheStartOfTheChunk() throws {
        let json = #"{"text":"Alles in een keer."}"#
        let segments = try TranscriptionResponseParser.parseOpenAI(Data(json.utf8), chunkDuration: 300)
        #expect(segments == [RawSegment(start: 0, end: 1.6, text: "Alles in een keer.")])
        let line = TranscriptSegment(speaker: .others, start: segments[0].start, end: segments[0].end, text: segments[0].text)
        #expect(SegmentTiming.corrected([line]) == [line])
    }

    @Test func returnsNothingForEmptyText() throws {
        #expect(try TranscriptionResponseParser.parseOpenAI(Data(#"{"text":""}"#.utf8), chunkDuration: 300).isEmpty)
    }

    @Test func dropsKnownWhisperHallucinations() {
        let others = [
            RawSegment(start: 0, end: 2, text: "Transcription by CastingWords"),
            RawSegment(start: 2, end: 4, text: "Ondertiteling door de Amara.org gemeenschap"),
            RawSegment(start: 4, end: 6, text: "Thanks for watching!"),
            RawSegment(start: 6, end: 8, text: "Bedankt voor het kijken."),
        ]
        #expect(TranscriptMerger.merge(others: others, me: []).isEmpty)
    }

    @Test func keepsClosingPhraseInsideRealSpeech() {
        let me = [RawSegment(start: 0, end: 3, text: "Thanks for watching the demo, any questions?")]
        #expect(TranscriptMerger.merge(others: [], me: me).count == 1)
    }
}
