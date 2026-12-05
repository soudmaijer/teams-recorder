import Testing
@testable import TeamsRecorderCore

struct EngineChoiceTests {
    @Test func groupsLocalBeforeRemote() {
        let groups = EngineChoices.grouped(local: ["small"], remote: ["openai/whisper-1"])
        #expect(groups.map(\.provider) == [.local, .remote])
        #expect(groups[0].choices == [EngineChoice(provider: .local, model: "small")])
    }

    @Test func leavesOutEmptyGroupsBlanksAndDuplicates() {
        let groups = EngineChoices.grouped(local: [], remote: ["a", " ", "a", "b"])
        #expect(groups.map(\.provider) == [.remote])
        #expect(groups[0].choices.map(\.model) == ["a", "b"])
    }

    @Test func resolvesPreferredChoiceWhenAvailable() {
        let groups = EngineChoices.grouped(local: ["small"], remote: ["a"])
        let preferred = EngineChoice(provider: .remote, model: "a")
        #expect(EngineChoices.resolve(preferred, in: groups) == preferred)
    }

    @Test func fallsBackToFirstChoiceWhenPreferredIsGone() {
        let groups = EngineChoices.grouped(local: ["small"], remote: ["a"])
        let gone = EngineChoice(provider: .local, model: "large-v3")
        #expect(EngineChoices.resolve(gone, in: groups) == EngineChoice(provider: .local, model: "small"))
        #expect(EngineChoices.resolve(gone, in: []) == nil)
    }

    @Test func describesChoice() {
        #expect(EngineChoice(provider: .local, model: "small").description == "Lokaal: small")
    }
}
