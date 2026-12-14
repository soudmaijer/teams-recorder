import Foundation
import Testing
@testable import TeamsRecorderCore

struct AnthropicMessagesTests {
    private let gateway = Provider(id: "g", name: "Gateway", baseURL: "https://gateway.example/anthropic",
                                   api: .anthropicMessages, keyHeader: "api-key")

    @Test func sendsTheKeyInEveryHeaderTheGatewayAsksFor() {
        let headers = gateway.authHeaders(apiKey: "sk-demo")
        #expect(headers["x-api-key"] == "sk-demo")
        #expect(headers["api-key"] == "sk-demo")
        #expect(headers["anthropic-version"] == "2023-06-01")
        #expect(headers["Authorization"] == nil)
    }

    @Test func openAICompatibleUsesBearerPlusTheExtraHeader() {
        var provider = Provider(id: "o", name: "O", baseURL: "https://x.example/v1")
        #expect(provider.authHeaders(apiKey: "k") == ["Authorization": "Bearer k"])
        provider.keyHeader = " api-key\n"
        #expect(provider.authHeaders(apiKey: "k") == ["Authorization": "Bearer k", "api-key": "k"])
        #expect(provider.authHeaders(apiKey: "") == [:])
    }

    @Test func providersSavedBeforeAreOpenAICompatible() throws {
        let old = Data(#"{"id":"o","name":"OpenRouter","baseURL":"https://openrouter.ai/api/v1"}"#.utf8)
        let provider = try JSONDecoder().decode(Provider.self, from: old)
        #expect(provider.kind == .chatCompletions)
        #expect(provider.keyHeader == nil)
    }

    @Test func urlFollowsTheSDK() throws {
        let base = try #require(URL(string: "https://gateway.example/anthropic"))
        #expect(AnthropicMessages.url(baseURL: base).absoluteString == "https://gateway.example/anthropic/v1/messages")
    }

    @Test func systemMessagesMoveToSystem() throws {
        let data = try AnthropicMessages.body(model: "claude-haiku-5-5", messages: [
            ChatMessage(role: "system", content: "Summarize."),
            ChatMessage(role: "user", content: "Transcript"),
        ])
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["system"] as? String == "Summarize.")
        #expect(json["stream"] as? Bool == true)
        #expect(json["max_tokens"] as? Int == AnthropicMessages.maxTokens)
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages == [["role": "user", "content": "Transcript"]])
        #expect(json["temperature"] == nil)
    }

    @Test func readsTextAndTheEnd() {
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Hallo"}}"#) == .content("Hallo"))
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"message_stop"}"#) == .done)
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"error","error":{"type":"overloaded_error","message":"Overloaded"}}"#) == .error("Overloaded"))
    }

    @Test func skipsEverythingElse() {
        #expect(AnthropicMessages.event(fromLine: "event: content_block_delta") == nil)
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"ping"}"#) == nil)
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"hmm"}}"#) == nil)
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#) == nil)
    }

    @Test func tooLongPromptFallsBackToParts() {
        #expect(ChatRequestError(status: 400, body: #"{"error":{"message":"prompt is too long: 250000 tokens > 200000 maximum"}}"#) == .contextTooLong)
    }

    @Test func connectionTestSendsAnEmptyMessagesRequest() throws {
        let request = try #require(ProviderCheck.request(for: gateway, apiKey: "sk-demo"))
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == "https://gateway.example/anthropic/v1/messages")
        #expect(request.value(forHTTPHeaderField: "api-key") == "sk-demo")
        #expect(ProviderCheck.outcome(status: 400, body: Data(), api: .anthropicMessages) == .connected(models: nil))
        #expect(ProviderCheck.outcome(status: 401, body: Data(), api: .anthropicMessages) == .unauthorized(status: 401))
        #expect(ProviderCheck.outcome(status: 400, body: Data()) == .failed(status: 400))
    }

    @Test func withAModelTheTestAsksOneToken() throws {
        let request = try #require(ProviderCheck.request(for: gateway, apiKey: "sk-demo", model: "claude-haiku-5-5"))
        let body = try #require(request.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "claude-haiku-5-5")
        #expect(json["max_tokens"] as? Int == 1)
        #expect(ProviderCheck.outcome(status: 200, body: Data(#"{"type":"message"}"#.utf8), api: .anthropicMessages) == .connected(models: nil))
    }

    @Test func theURLWorksWithOrWithoutSlashAndV1() throws {
        for base in ["https://gw.example/anthropic", "https://gw.example/anthropic/", "https://gw.example/anthropic/v1", "https://gw.example/anthropic/v1/messages"] {
            let url = try #require(URL(string: base))
            #expect(AnthropicMessages.url(baseURL: url).absoluteString.hasSuffix("/anthropic/v1/messages"), "\(base)")
        }
    }

    @Test func theURLPicksTheAPI() {
        #expect(ProviderAPI.detected(baseURL: "https://api-ai.example.nl/anthropic/") == .anthropicMessages)
        #expect(ProviderAPI.detected(baseURL: "https://api.anthropic.com") == .anthropicMessages)
        #expect(ProviderAPI.detected(baseURL: "https://api-ai.example.nl/openai/v1") == .chatCompletions)
        #expect(ProviderAPI.detected(baseURL: "http://localhost:11434/v1") == nil)
    }

    @Test func automaticFollowsTheURLThenTheModel() {
        let gatewayAuto = Provider(id: "a", name: "A", baseURL: "https://gw.example/anthropic")
        #expect(gatewayAuto.kind(for: nil) == .anthropicMessages)
        let plain = Provider(id: "p", name: "P", baseURL: "https://gw.example/llm")
        #expect(plain.kind(for: "claude-haiku-5-5") == .anthropicMessages)
        #expect(plain.kind(for: "anthropic/claude-haiku-5.5") == .chatCompletions)
        #expect(plain.kind(for: "gpt-5") == .chatCompletions)
        #expect(plain.kind(for: nil) == .chatCompletions)
        #expect(plain.authHeaders(apiKey: "k", model: "claude-haiku-5-5")["x-api-key"] == "k")
        let openRouter = Provider(id: "o", name: "O", baseURL: "https://openrouter.ai/api/v1")
        #expect(openRouter.kind(for: "anthropic/claude-sonnet-5.5") == .chatCompletions)
    }

    @Test func aChosenAPIWinsOverURLAndModel() {
        let fixed = Provider(id: "f", name: "F", baseURL: "https://gw.example/anthropic", api: .chatCompletions)
        #expect(fixed.kind(for: "claude-haiku-5-5") == .chatCompletions)
    }

    @Test func anthropicPresetSpeaksMessages() {
        #expect(ProviderAPI.forPreset(baseURL: "https://api.anthropic.com") == .anthropicMessages)
        #expect(ProviderAPI.forPreset(baseURL: "https://openrouter.ai/api/v1") == .chatCompletions)
    }
}

struct HeaderLinesTests {
    @Test func showsWhatIsSentWithoutTheKey() {
        let provider = Provider(id: "g", name: "G", baseURL: "https://gateway.example/anthropic", api: .anthropicMessages, keyHeader: "api-key")
        #expect(ProviderInput.headerLines(provider.authHeaders(apiKey: "sk-demo-0123456789")) == [
            "anthropic-version: 2023-06-01",
            "api-key: sk-dem…6789",
            "x-api-key: sk-dem…6789",
        ])
        let openAI = Provider(id: "o", name: "O", baseURL: "https://x.example/v1")
        #expect(ProviderInput.headerLines(openAI.authHeaders(apiKey: "short")) == ["Authorization: Bearer •••••"])
    }
}
