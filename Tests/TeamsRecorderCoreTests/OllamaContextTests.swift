import Foundation
import Testing
@testable import TeamsRecorderCore

struct OllamaContextTests {
    @Test func findsTheServerBehindTheBaseURL() throws {
        let ollama = try #require(URL(string: "http://localhost:11434/v1"))
        #expect(OllamaContext.serverURL(forBaseURL: ollama)?.appendingPathComponent("api/ps").absoluteString == "http://localhost:11434/api/ps")
        let other = try #require(URL(string: "https://openrouter.ai/api/v1"))
        #expect(OllamaContext.serverURL(forBaseURL: other) == nil)
    }

    @Test func readsTheContextOfTheLoadedModel() {
        let data = Data(#"{"models":[{"name":"other:7b","context_length":8192},{"name":"gemma4:latest","context_length":4096}]}"#.utf8)
        #expect(OllamaContext.size(of: "gemma4", inRunningModels: data) == 4096)
        #expect(OllamaContext.size(of: "missing", inRunningModels: data) == nil)
    }

    @Test func splitsOrRefusesInsteadOfLosingText() {
        #expect(OllamaContext.plan(transcriptTokens: 20_000, contextSize: 32_768) == .whole)
        #expect(OllamaContext.plan(transcriptTokens: 40_000, contextSize: 32_768) == .inParts(partTokens: 24_000))
        #expect(OllamaContext.plan(transcriptTokens: 40_000, contextSize: 16_384) == .inParts(partTokens: 10_384))
        #expect(OllamaContext.plan(transcriptTokens: 10_000, contextSize: 4_096) == .contextTooSmall)
    }
}
