import Foundation

/// The Anthropic Messages API (`POST {base}/v1/messages`), streamed. The base URL is the part before `/v1`,
/// as in the Anthropic SDKs: `https://api.anthropic.com` or a gateway such as `https://gateway.example/anthropic`.
public enum AnthropicMessages {
    /// The oldest version every Anthropic-compatible gateway accepts. The request sends no sampling settings,
    /// so the newer versions would change nothing here.
    public static let version = "2023-06-01"
    /// Room for a long summary. Current Claude models allow far more; older ones allow at least this.
    public static let maxTokens = 32_000

    /// Also right when the base URL already ends in /v1 or /v1/messages, or has a slash at the end.
    public static func url(baseURL: URL) -> URL {
        if baseURL.lastPathComponent == "messages" { return baseURL }
        let v1 = baseURL.lastPathComponent == "v1" ? baseURL : baseURL.appendingPathComponent("v1")
        return v1.appendingPathComponent("messages")
    }

    /// System messages go into `system`; the rest keeps its order.
    public static func body(model: String, messages: [ChatMessage]) throws -> Data {
        struct Message: Encodable { let role: String; let content: String }
        struct Body: Encodable {
            let model: String
            let max_tokens: Int
            let system: String?
            let messages: [Message]
            let stream = true
        }
        let system = messages.filter { $0.role == "system" }.map(\.content).joined(separator: "\n\n")
        let rest = messages.filter { $0.role != "system" }.map { Message(role: $0.role, content: $0.content) }
        return try JSONEncoder().encode(Body(model: model, max_tokens: maxTokens, system: system.isEmpty ? nil : system, messages: rest))
    }

    /// The event in one line of the stream. Only text counts; thinking, pings and bookkeeping are skipped.
    public static func event(fromLine line: String) -> ChatStreamEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        struct Event: Decodable {
            struct Delta: Decodable { let type: String?; let text: String?; let stop_reason: String? }
            struct Failure: Decodable { let type: String?; let message: String? }
            let type: String
            let delta: Delta?
            let error: Failure?
        }
        guard let event = try? JSONDecoder().decode(Event.self, from: Data(payload.utf8)) else { return nil }
        switch event.type {
        case "content_block_delta":
            guard event.delta?.type == "text_delta", let text = event.delta?.text, !text.isEmpty else { return nil }
            return .content(text)
        case "message_delta":
            return event.delta?.stop_reason == "max_tokens" ? .cutOff : nil
        case "message_stop":
            return .done
        case "error":
            return .error(event.error?.message ?? event.error?.type ?? "")
        default:
            return nil
        }
    }
}
