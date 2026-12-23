import Testing
@testable import TeamsRecorderCore

struct CutOffAnswerTests {
    @Test func openAICompatibleReportsTheOutputLimit() {
        #expect(ChatStreamParser.event(fromLine: #"data: {"choices":[{"delta":{},"finish_reason":"length"}]}"#) == .cutOff)
        #expect(ChatStreamParser.event(fromLine: #"data: {"choices":[{"delta":{},"finish_reason":"stop"}]}"#) == nil)
    }

    @Test func anthropicReportsTheOutputLimit() {
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"message_delta","delta":{"stop_reason":"max_tokens"}}"#) == .cutOff)
        #expect(AnthropicMessages.event(fromLine: #"data: {"type":"message_delta","delta":{"stop_reason":"end_turn"}}"#) == nil)
    }
}
