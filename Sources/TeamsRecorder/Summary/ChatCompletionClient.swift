import Foundation
import OSLog
import TeamsRecorderCore

/// Calls a chat model with streaming: an OpenAI-compatible `/chat/completions` endpoint (OpenRouter, OpenAI, Ollama,
/// LM Studio, llama-server) or the Anthropic Messages API.
struct ChatCompletionClient {
    let baseURL: URL
    let model: String
    /// Optional: local servers usually need none.
    let apiKey: String
    /// The kind of API and the key headers; the default is a local OpenAI-compatible server.
    var provider = Provider(id: "local", name: "local", baseURL: "")
    /// llama-server reports how much of the prompt it has read; other servers may reject the unknown field.
    var reportsPromptProgress = false

    /// The context size Ollama gives this model; nil for another server, or when Ollama does not tell.
    /// Loads the model first (a request without a prompt): only a loaded model has a known size.
    func ollamaContextSize() async -> Int? {
        guard let server = OllamaContext.serverURL(forBaseURL: baseURL) else { return nil }
        var load = URLRequest(url: server.appendingPathComponent("api/generate"))
        load.httpMethod = "POST"
        load.timeoutInterval = 600
        load.setValue("application/json", forHTTPHeaderField: "Content-Type")
        var running = URLRequest(url: server.appendingPathComponent("api/ps"))
        for (name, value) in provider.authHeaders(apiKey: apiKey, model: model) {
            load.setValue(value, forHTTPHeaderField: name)
            running.setValue(value, forHTTPHeaderField: name)
        }
        load.httpBody = try? JSONEncoder().encode(["model": model])
        guard (try? await URLSession.shared.data(for: load)) != nil,
              let (data, _) = try? await URLSession.shared.data(for: running) else { return nil }
        return OllamaContext.size(of: model, inRunningModels: data)
    }

    /// Streams the answer and calls `onEvent` for prompt progress and each piece of text. Returns the whole answer.
    func complete(_ messages: [ChatMessage], onEvent: @MainActor (ChatStreamEvent) -> Void = { _ in }) async throws -> String {
        struct Body: Encodable {
            let model: String
            let messages: [ChatMessage]
            let stream = true
            let return_progress: Bool?
        }

        let isAnthropic = provider.kind(for: model) == .anthropicMessages
        var request = URLRequest(url: isAnthropic ? AnthropicMessages.url(baseURL: baseURL) : baseURL.appendingPathComponent("chat/completions"))
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (name, value) in provider.authHeaders(apiKey: apiKey, model: model) { request.setValue(value, forHTTPHeaderField: name) }
        request.httpBody = isAnthropic
            ? try AnthropicMessages.body(model: model, messages: messages)
            : try JSONEncoder().encode(Body(model: model, messages: messages, return_progress: reportsPromptProgress ? true : nil))

        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            var body = ""
            for try await line in bytes.lines where body.count < 1000 { body += line }
            logger.error("Chat API returned HTTP \(status): \(body, privacy: .private)")
            throw ChatRequestError(status: status, body: body)
        }

        var answer = ""
        var finished = false
        for try await line in bytes.lines {
            guard let event = isAnthropic ? AnthropicMessages.event(fromLine: line) : ChatStreamParser.event(fromLine: line) else { continue }
            switch event {
            case .content(let text): answer += text
            case .done: break
            case .error(let message):
                logger.error("Chat API error in stream: \(message, privacy: .private)")
                throw ChatRequestError(status: 400, body: message)
            case .cutOff:
                logger.error("The model stopped at its output limit after \(answer.count) characters")
                throw ChatCompletionParser.Failure(message: String(localized: "Het model stopte halverwege: het antwoord is te lang voor dit model. Kies een ander model."))
            case .promptProgress: break
            }
            await onEvent(event)
            if event == .done { finished = true; break }
        }
        // A stream that stops without [DONE] (or message_stop) was cut off, for example because the server stopped.
        guard finished else {
            logger.error("Chat stream ended without [DONE] after \(answer.count) characters")
            throw ChatCompletionParser.Failure(message: String(localized: "De verbinding met het model viel weg. Probeer het opnieuw."))
        }
        let content = ChatCompletionParser.stripThinking(answer).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else {
            throw ChatCompletionParser.Failure(message: String(localized: "Het model gaf een leeg antwoord."))
        }
        return content
    }

    private var logger: Logger { Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "summary") }
}
