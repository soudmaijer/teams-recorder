import Foundation

/// Ollama cuts a prompt that does not fit its context without an error, and its default context can be as
/// small as 4096 tokens. So the app asks for the context size first and splits the transcript itself.
public enum OllamaContext {
    /// The root of the Ollama server (without `/v1`), or nil when this is not Ollama on its default port.
    public static func serverURL(forBaseURL baseURL: URL) -> URL? {
        guard baseURL.port == 11434 else { return nil }
        return baseURL.lastPathComponent == "v1" ? baseURL.deletingLastPathComponent() : baseURL
    }

    /// The context of a loaded model, from the answer of `GET /api/ps`.
    public static func size(of model: String, inRunningModels data: Data) -> Int? {
        struct Answer: Decodable {
            struct Model: Decodable { let name: String; let context_length: Int? }
            let models: [Model]
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { return nil }
        return answer.models.first { fullName($0.name) == fullName(model) }?.context_length
    }

    /// "gemma4" and "gemma4:latest" are the same model.
    private static func fullName(_ model: String) -> String {
        model.contains(":") ? model : model + ":latest"
    }

    public enum Plan: Equatable, Sendable {
        case whole
        case inParts(partTokens: Int)
        case contextTooSmall
    }

    /// Below this a part holds a few minutes of talk, and the notes of all parts no longer fit together.
    static let minimumPartTokens = 4_000

    public static func plan(transcriptTokens: Int, contextSize: Int) -> Plan {
        let room = contextSize - ContextPlanner.reservedTokens
        if transcriptTokens <= room { return .whole }
        return room >= minimumPartTokens ? .inParts(partTokens: min(room, ContextPlanner.providerPartTokens)) : .contextTooSmall
    }
}
