import Foundation
import Testing
@testable import TeamsRecorderCore

struct EchoFilterTests {
    private func line(_ speaker: Speaker, _ text: String, _ start: TimeInterval, _ end: TimeInterval) -> TranscriptSegment {
        TranscriptSegment(speaker: speaker, start: start, end: end, text: text)
    }

    @Test func leavesOutYourCopyOfTheirSentence() {
        let segments = [line(.others, "Ik ben op een kantoor, ja.", 5, 7), line(.me, "Ik ben op een kantoor, ja.", 5.2, 7)]
        #expect(EchoFilter.withoutEcho(segments).map(\.speaker) == [.others])
    }

    @Test func leavesOutAPartialCopy() {
        let segments = [line(.others, "Maar ik zal even, wacht even, doe ik even mijn mute uit.", 8, 12), line(.me, "Maar ik zal even...", 8.4, 9)]
        #expect(EchoFilter.withoutEcho(segments).count == 1)
    }

    @Test func keepsYourAnswerWithTheSameWordsSpreadOut() {
        let segments = [line(.others, "Dat is niet wat ik bedoel, het is akkoord, ja, als dat afdoende is.", 363, 371),
                        line(.me, "Ja, dat is akkoord.", 372, 374)]
        #expect(EchoFilter.withoutEcho(segments).count == 2)
    }

    @Test func keepsShortAnswersAndLinesAtAnotherTime() {
        #expect(EchoFilter.withoutEcho([line(.others, "Ja.", 1, 2), line(.me, "Ja.", 1, 2)]).count == 2)
        #expect(EchoFilter.withoutEcho([line(.others, "Ik ben op kantoor.", 1, 3), line(.me, "Ik ben op kantoor.", 30, 32)]).count == 2)
    }
}
