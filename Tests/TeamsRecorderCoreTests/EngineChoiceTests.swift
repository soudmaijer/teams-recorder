import Foundation
import Testing
@testable import TeamsRecorderCore

struct EngineChoiceTests {
    private let openRouter = Provider(id: "openrouter", name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1")
    private let ollama = Provider(id: "ollama", name: "Ollama", baseURL: "http://localhost:11434/v1")

    @Test func groupsLocalFirstThenProvidersInOrder() {
        let groups = EngineChoices.grouped(local: ["small"], providers: [(ollama, ["qwen"]), (openRouter, ["a"])])
        #expect(groups.map(\.title) == ["Lokaal (ingebouwd)", "Ollama", "OpenRouter"])
        #expect(groups[0].choices == [.local("small")])
        #expect(groups[1].choices == [EngineChoice(source: "ollama", model: "qwen")])
    }

    @Test func leavesOutEmptyGroupsBlanksAndDuplicates() {
        let groups = EngineChoices.grouped(local: [], providers: [(openRouter, ["a", " ", "a", "b"]), (ollama, [])])
        #expect(groups.map(\.source) == ["openrouter"])
        #expect(groups[0].choices.map(\.model) == ["a", "b"])
    }

    @Test func resolvesPreferredChoiceWhenAvailable() {
        let groups = EngineChoices.grouped(local: ["small"], providers: [(openRouter, ["a"])])
        let preferred = EngineChoice(source: "openrouter", model: "a")
        #expect(EngineChoices.resolve(preferred, in: groups) == preferred)
    }

    @Test func fallsBackToFirstChoiceWhenProviderIsRemoved() {
        let groups = EngineChoices.grouped(local: ["small"], providers: [])
        let gone = EngineChoice(source: "openrouter", model: "a")
        #expect(EngineChoices.resolve(gone, in: groups) == .local("small"))
    }

    @Test func labelsChoiceWithProviderName() {
        #expect(EngineChoices.label(for: .local("small"), providers: []) == "Lokaal: small")
        #expect(EngineChoices.label(for: EngineChoice(source: "openrouter", model: "a"), providers: [openRouter]) == "OpenRouter: a")
    }

    @Test func decodesChoiceStoredBeforeProviders() throws {
        let choice = try JSONDecoder().decode(EngineChoice.self, from: Data(#"{"provider":"remote","model":"a"}"#.utf8))
        #expect(choice == EngineChoice(source: "remote", model: "a"))
    }

    @Test func makesUniqueProviderIDs() {
        #expect(Provider.newID(for: "LM Studio", existing: []) == "lm-studio")
        #expect(Provider.newID(for: "OpenRouter", existing: [openRouter]) == "openrouter-2")
    }

    @Test func namesProviderAfterKnownURL() {
        #expect(Provider.name(for: "https://openrouter.ai/api/v1") == "OpenRouter")
        #expect(Provider.name(for: "http://localhost:1234/v1") == "LM Studio")
        #expect(Provider.name(for: "https://llm.example.com/v1") == "llm.example.com")
    }
}
