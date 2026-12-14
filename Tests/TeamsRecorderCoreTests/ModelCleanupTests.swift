import Testing
@testable import TeamsRecorderCore

struct ModelCleanupTests {
    @Test func freeModelCanBeRemoved() {
        #expect(ModelCleanup.blocker(for: "small", defaultModelIDs: ["large-v3"], isWorking: false, downloading: []) == nil)
    }

    @Test func defaultModelIsBlocked() {
        #expect(ModelCleanup.blocker(for: "large-v3", defaultModelIDs: ["large-v3"], isWorking: false, downloading: []) == .isDefault)
    }

    @Test func nothingIsRemovedWhileWorking() {
        #expect(ModelCleanup.blocker(for: "small", defaultModelIDs: [], isWorking: true, downloading: []) == .inUse)
    }

    @Test func downloadingModelIsBlocked() {
        #expect(ModelCleanup.blocker(for: "small", defaultModelIDs: [], isWorking: false, downloading: ["small"]) == .downloading)
    }

    @Test func knowsEveryModelAndTheVADFile() {
        let known = ModelCleanup.knownEntries
        #expect(known.contains("ggml-large-v3.bin"))
        #expect(known.contains("ggml-silero-v5.1.2.bin"))
        #expect(known.contains("gemma-4-12b-it-Q4_K_M.gguf"))
        #expect(known.contains("qwen4-35b-a3b"))
    }

    @Test func findsStrayEntriesButNotHiddenOnes() {
        let entries = ["ggml-large-v3.bin", "qwen4-35b-a3b", "old-model.gguf", ".DS_Store", "CFNetworkDownload_x.tmp"]
        #expect(ModelCleanup.strayEntries(in: entries) == ["CFNetworkDownload_x.tmp", "old-model.gguf"])
    }
}
