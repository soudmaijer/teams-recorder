import Foundation
import OSLog
import TeamsRecorderCore

/// Calls an OpenAI-compatible `/chat/completions` endpoint: OpenRouter, OpenAI, Ollama or LM Studio.
struct ChatCompletionClient {
    let baseURL: URL
    let model: String
    /// Optional: local servers usually need none.
    let apiKey: String

    func complete(_ messages: [ChatMessage]) async throws -> String {
        struct Body: Encodable {
            let model: String
            let messages: [ChatMessage]
        }

        var request = URLRequest(url: baseURL.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(Body(model: model, messages: messages))

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            let body = String(decoding: data.prefix(1000), as: UTF8.self)
            Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "summary")
                .error("Chat API returned HTTP \(status): \(body, privacy: .public)")
            throw ChatRequestError(status: status, body: body)
        }
        return try ChatCompletionParser.content(from: data)
    }
}
