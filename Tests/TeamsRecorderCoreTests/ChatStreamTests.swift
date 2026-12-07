import Foundation
import Testing
@testable import TeamsRecorderCore

struct ChatStreamTests {
    @Test func readsPromptProgressFromLlamaServer() {
        let line = #"data: {"choices":[{"finish_reason":null,"index":0,"delta":{"role":"assistant","content":null}}],"prompt_progress":{"total":32,"cache":0,"processed":28,"time_ms":283}}"#
        #expect(ChatStreamParser.event(fromLine: line) == .promptProgress(processed: 28, total: 32))
    }

    @Test func cachedTokensCountAsRead() {
        let line = #"data: {"choices":[],"prompt_progress":{"total":10,"cache":90,"processed":5}}"#
        #expect(ChatStreamParser.event(fromLine: line) == .promptProgress(processed: 95, total: 100))
    }

    @Test func readsContentDeltasAndTheEnd() {
        #expect(ChatStreamParser.event(fromLine: ###"data: {"choices":[{"delta":{"content":"## Samen"}}]}"###) == .content("## Samen"))
        #expect(ChatStreamParser.event(fromLine: "data: [DONE]") == .done)
    }

    @Test func skipsCommentsAndEmptyDeltas() {
        #expect(ChatStreamParser.event(fromLine: ": OPENROUTER PROCESSING") == nil)
        #expect(ChatStreamParser.event(fromLine: "") == nil)
        #expect(ChatStreamParser.event(fromLine: #"data: {"choices":[{"delta":{"role":"assistant"}}]}"#) == nil)
    }

    @Test func readsAnErrorInTheStream() {
        #expect(ChatStreamParser.event(fromLine: #"data: {"error":{"message":"overloaded"}}"#) == .error("overloaded"))
    }

    @Test func progressTextShowsPartPhaseAndElapsedTime() {
        let start = Date(timeIntervalSince1970: 0)
        let progress = SummaryProgress(phase: .reading(fraction: 0.454), part: (2, 3), startedAt: start)
        #expect(progress.text(at: start + 72) == "Deel 2 van 3 · Transcript lezen… 45% · 1:12")
        #expect(progress.fraction == 0.454)
    }

    @Test func progressTextForLoadingAndWriting() {
        let start = Date(timeIntervalSince1970: 0)
        #expect(SummaryProgress(phase: .loadingModel(name: "gemma-4-12b", contextSize: 65_536), startedAt: start).text(at: start + 5)
            == "Model laden (gemma-4-12b, 64k context)… · 0:05")
        #expect(SummaryProgress(phase: .writing(words: 320), startedAt: start).text(at: start)
            == "Samenvatting schrijven… 320 woorden · 0:00")
        #expect(SummaryProgress.wordCount("## Samenvatting\nHet team  bekeek") == 5)
    }
}
