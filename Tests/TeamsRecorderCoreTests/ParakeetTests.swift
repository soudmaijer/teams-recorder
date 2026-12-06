import Testing
@testable import TeamsRecorderCore

struct ParakeetTests {
    private func tokens(_ parts: [(String, Double, Double)]) -> [TimedToken] {
        parts.map { TimedToken(text: $0.0, start: $0.1, end: $0.2) }
    }

    @Test func joinsWordPiecesAndSplitsOnFullStop() {
        let segments = TokenSegmenter.segments(from: tokens([
            ("▁Goede", 0.0, 0.3), ("morgen", 0.3, 0.6), (".", 0.6, 0.7),
            ("▁Hoe", 1.0, 1.2), ("▁gaat", 1.2, 1.4), ("▁het", 1.4, 1.5), ("?", 1.5, 1.6),
        ]))
        #expect(segments.map(\.text) == ["Goedemorgen.", "Hoe gaat het?"])
        #expect(segments[1].start == 1.0)
        #expect(segments[1].end == 1.6)
    }

    @Test func splitsOnLongPause() {
        let segments = TokenSegmenter.segments(from: tokens([("▁ja", 0, 0.4), ("▁oké", 2.0, 2.4)]))
        #expect(segments.map(\.text) == ["ja", "oké"])
    }

    @Test func cutsLongSpeechWithoutPunctuation() {
        let words = (0..<40).map { ("▁woord", Double($0), Double($0) + 0.9) }
        let segments = TokenSegmenter.segments(from: tokens(words))
        #expect(segments.count == 2)
        #expect(segments.allSatisfy { $0.end - $0.start <= TokenSegmenter.maximumLength })
    }

    @Test func returnsNothingForNoTokens() {
        #expect(TokenSegmenter.segments(from: []).isEmpty)
    }

    @Test func recommendsParakeetOnAppleSiliconAndWhisperOnIntel() {
        #expect(LocalTranscriptionAdvisor.recommendedModelID(on: MacHardware(memoryGB: 16, isAppleSilicon: true)) == "parakeet-v3")
        #expect(LocalTranscriptionAdvisor.recommendedModelID(on: MacHardware(memoryGB: 64, isAppleSilicon: false)) == "large-v3-turbo")
    }
}
