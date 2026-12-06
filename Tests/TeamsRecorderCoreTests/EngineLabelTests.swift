import Testing
@testable import TeamsRecorderCore

struct EngineLabelTests {
    @Test func localModelRunsOnThisMac() {
        let label = EngineLabel("Lokaal: large-v3-turbo")
        #expect(label.provider == nil)
        #expect(label.model == "large-v3-turbo")
        #expect(label.place == "op deze Mac")
    }

    @Test func providerModelKeepsSlashes() {
        let label = EngineLabel("OpenRouter: openai/whisper-1")
        #expect(label.provider == "OpenRouter")
        #expect(label.model == "openai/whisper-1")
        #expect(label.place == "via OpenRouter")
    }

    @Test func labelWithoutSourceIsOnlyAModel() {
        #expect(EngineLabel("small") == EngineLabel("Lokaal: small"))
    }
}
