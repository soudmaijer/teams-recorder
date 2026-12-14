import Testing
@testable import TeamsRecorderCore

struct LocalChatModelTests {
    @Test func offersNoLocalModelWith16GB() {
        let mac = MacHardware(memoryGB: 16, isAppleSilicon: true)
        #expect(LocalChatModelAdvisor.supported(on: mac).isEmpty)
        #expect(LocalChatModelAdvisor.recommended(on: mac) == nil)
        #expect(LocalChatModelAdvisor.reasonForNoLocalModels(on: mac) != nil)
    }

    @Test func offersNoLocalModelOnIntel() {
        let mac = MacHardware(memoryGB: 64, isAppleSilicon: false)
        #expect(LocalChatModelAdvisor.supported(on: mac).isEmpty)
        #expect(LocalChatModelAdvisor.reasonForNoLocalModels(on: mac)?.contains("Apple Silicon") == true)
    }

    @Test func recommendsQwenWith24GB() {
        let mac = MacHardware(memoryGB: 24, isAppleSilicon: true)
        #expect(LocalChatModelAdvisor.supported(on: mac).map(\.id) == ["qwen3.5-9b"])
        #expect(LocalChatModelAdvisor.recommended(on: mac)?.id == "qwen3.5-9b")
    }

    @Test func recommendsLargestModelWith48GB() {
        let mac = MacHardware(memoryGB: 48, isAppleSilicon: true)
        #expect(LocalChatModelAdvisor.supported(on: mac).count == 4)
        #expect(LocalChatModelAdvisor.recommended(on: mac)?.id == "gemma-4-12b")
        #expect(LocalChatModelAdvisor.reasonForNoLocalModels(on: mac) == nil)
    }

    @Test func buildsHuggingFaceDownloadURL() {
        let model = LocalChatModel.named("qwen3.5-9b")!
        #expect(model.downloadURLs.map(\.absoluteString) == ["https://huggingface.co/unsloth/Qwen3.5-9B-GGUF/resolve/main/Qwen3.5-9B-Q4_K_M.gguf"])
    }
}
