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

    @Test func leavesOutAnEchoSeveralSecondsLaterWithSmallDifferences() {
        let segments = [line(.others, "Sanne de Boer stuurt de planning morgen naar iedereen.", 40, 44),
                        line(.me, "Sanne de Boer stuurt de planning morgen naar iedereen", 46, 49),
                        line(.me, "Sanne, de Boer stuurt de planning morgen aan iedereen.", 34, 38)]
        #expect(EchoFilter.withoutEcho(segments).map(\.speaker) == [.others])
    }

    @Test func keepsYourOwnSpeechAtTheSameTime() {
        let segments = [line(.others, "Mark Jansen heeft de offerte gisteren verstuurd.", 10, 13),
                        line(.me, "Prima, dan kijk ik er vanmiddag naar.", 12, 14)]
        #expect(EchoFilter.withoutEcho(segments).count == 2)
    }

    @Test func keepsShortRepliesEvenWhenTheyMatch() {
        #expect(EchoFilter.withoutEcho([line(.others, "Oké.", 1, 2), line(.me, "Oké.", 1.5, 2)]).count == 2)
        #expect(EchoFilter.withoutEcho([line(.others, "Ja, prima.", 1, 2), line(.me, "Ja, prima.", 1, 2)]).count == 2)
    }

    @Test func keepsTheSameSentenceFarApartInTime() {
        let segments = [line(.others, "Sanne de Boer stuurt de planning morgen.", 10, 13),
                        line(.me, "Sanne de Boer stuurt de planning morgen.", 19, 22)]
        #expect(EchoFilter.withoutEcho(segments).count == 2)
    }

    @Test func leavesOutAFragmentInsideALongerLineOfTheirs() {
        let segments = [line(.others, "We beginnen met de cijfers van vorige week en daarna bespreken we de nieuwe planning voor het project.", 100, 130),
                        line(.me, "daarna bespreken we de nieuwe planning", 118, 121)]
        #expect(EchoFilter.withoutEcho(segments).map(\.speaker) == [.others])
    }

    @Test func similarityComparesNormalisedWords() {
        #expect(EchoFilter.similarity(EchoFilter.words("Oké, dus  WE gaan!"), EchoFilter.words("oké dus we gaan")) == 1)
        #expect(EchoFilter.similarity(EchoFilter.words("een twee drie"), EchoFilter.words("vier vijf zes")) == 0)
    }

    @Test func mergingTracksLeavesOutTheEcho() {
        let others = [RawSegment(start: 5, end: 8, text: "Mark Jansen neemt de notulen vandaag.")]
        let me = [RawSegment(start: 9, end: 12, text: "Mark Jansen neemt de notulen vandaag"), RawSegment(start: 13, end: 14, text: "Ja.")]
        #expect(TranscriptMerger.merge(others: others, me: me).map(\.text) == ["Mark Jansen neemt de notulen vandaag.", "Ja."])
    }

    /// The pairwise rule as it was written before words were split once per line.
    private func referenceIsEcho(_ mine: TranscriptSegment, of theirs: TranscriptSegment) -> Bool {
        let startsClose = abs(theirs.start - mine.start) <= EchoFilter.maxStartDistance
        let overlaps = theirs.start <= mine.end + EchoFilter.maxGap && theirs.end >= mine.start - EchoFilter.maxGap
        guard startsClose || overlaps else { return false }
        let myWords = EchoFilter.words(mine.text), theirWords = EchoFilter.words(theirs.text)
        guard myWords.joined(separator: " ").count >= EchoFilter.minimumLength else { return false }
        if startsClose && EchoFilter.similarity(myWords, theirWords) >= EchoFilter.minimumSimilarity { return true }
        guard myWords.count >= EchoFilter.minimumWords else { return false }
        return Double(EchoFilter.longestCommonRun(myWords, theirWords)) / Double(myWords.count) >= EchoFilter.minimumShare
    }

    @Test func givesTheSameResultAsComparingEveryPair() {
        let sentences = ["Ik ben op een kantoor, ja.", "Maar ik zal even, wacht even, doe ik even mijn mute uit.", "Ja.",
                         "Dat is akkoord, dus we gaan door.", "Dus we gaan door met het plan van vorige week.", "Oké, dan stoppen we hier."]
        var segments: [TranscriptSegment] = []
        for index in 0..<60 {
            let start = TimeInterval(index * 3)
            let speaker: Speaker = index % 3 == 0 ? .me : .others
            // Yours repeat a nearby sentence of theirs or a piece of it, so both rules take part.
            let sentence = sentences[(index + (index % 2 == 0 ? 0 : index % 5)) % sentences.count]
            let text = index % 4 == 0 ? String(sentence.prefix(sentence.count * 3 / 4)) : sentence
            segments.append(line(speaker, text, start, start + 2 + TimeInterval(index % 4) * 4))
        }
        let others = segments.filter { $0.speaker == .others }
        let expected = segments.filter { segment in
            segment.speaker != .me || !others.contains { referenceIsEcho(segment, of: $0) }
        }

        #expect(EchoFilter.withoutEcho(segments) == expected)
        #expect(expected.count < segments.count)
    }
}
