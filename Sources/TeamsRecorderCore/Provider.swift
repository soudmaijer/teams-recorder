import Foundation

/// A server with an OpenAI-compatible API: a remote provider (OpenRouter, OpenAI) or a server
/// on your own network (Ollama, LM Studio). Its API key is kept in the Keychain.
public struct Provider: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var baseURL: String
    /// Nil is "Automatisch": the base URL decides, then the model (see `kind(for:)`).
    public var api: ProviderAPI?
    /// A header that carries the API key as well, for gateways that ask for one (for example `api-key`).
    public var keyHeader: String?

    public init(id: String, name: String, baseURL: String, api: ProviderAPI? = nil, keyHeader: String? = nil) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
        self.api = api
        self.keyHeader = keyHeader
    }

    /// The API without knowing the model: the chosen one, or what the base URL says, or OpenAI-compatible.
    public var kind: ProviderAPI { kind(for: nil) }

    /// The API for a request with `model`: the chosen one; on Automatisch the base URL, then the model
    /// (a bare Anthropic model ID such as `claude-haiku-5-5`), then OpenAI-compatible.
    /// `anthropic/claude-…` (OpenRouter style) stays OpenAI-compatible.
    public func kind(for model: String?) -> ProviderAPI {
        if let api { return api }
        if let detected = ProviderAPI.detected(baseURL: baseURL) { return detected }
        if let model, model.lowercased().hasPrefix("claude-") { return .anthropicMessages }
        return .chatCompletions
    }

    /// The headers that carry the key: per API, plus the extra key header when one is set.
    public func authHeaders(apiKey: String, model: String? = nil) -> [String: String] {
        let kind = kind(for: model)
        var headers: [String: String] = [:]
        if kind == .anthropicMessages { headers["anthropic-version"] = AnthropicMessages.version }
        guard !apiKey.isEmpty else { return headers }
        switch kind {
        case .chatCompletions: headers["Authorization"] = "Bearer \(apiKey)"
        case .anthropicMessages: headers["x-api-key"] = apiKey
        }
        if let name = keyHeader.map(ProviderInput.cleaned), !name.isEmpty { headers[name] = apiKey }
        return headers
    }

    public var isOpenRouter: Bool { URL(string: baseURL)?.host == "openrouter.ai" }

    /// Cloud providers you can add with one click.
    public static let cloudPresets: [(name: String, baseURL: String)] = [
        ("OpenRouter", "https://openrouter.ai/api/v1"),
        ("OpenAI", "https://api.openai.com/v1"),
        ("Anthropic", "https://api.anthropic.com"),
    ]

    /// Servers you run yourself that you can add with one click. llama-server is not listed:
    /// the app runs its own for the built-in models.
    public static let ownServerPresets: [(name: String, baseURL: String)] = [
        ("Ollama", "http://localhost:11434/v1"),
        ("LM Studio", "http://localhost:1234/v1"),
    ]

    public static var presets: [(name: String, baseURL: String)] { cloudPresets + ownServerPresets }

    /// A readable name for a base URL: the preset name, or the host.
    public static func name(for baseURL: String) -> String {
        let url = URL(string: baseURL)
        if let preset = presets.first(where: { URL(string: $0.baseURL)?.host == url?.host && URL(string: $0.baseURL)?.port == url?.port }) {
            return preset.name
        }
        return url?.host ?? baseURL
    }

    /// An ID that is not used yet, made from the name: "openrouter", "openrouter-2".
    public static func newID(for name: String, existing: [Provider]) -> String {
        let base = name.lowercased().map { $0.isLetter || $0.isNumber ? $0 : "-" }.reduce(into: "") { $0.append($1) }
        let ids = Set(existing.map(\.id))
        if !ids.contains(base) && !base.isEmpty { return base }
        var number = 2
        while ids.contains("\(base)-\(number)") { number += 1 }
        return "\(base)-\(number)"
    }
}

/// What you type or paste as a provider address or API key. Neither can hold spaces or line breaks,
/// but a pasted key often brings one along, unseen in a hidden field.
public enum ProviderInput {
    public static func cleaned(_ text: String) -> String {
        text.filter { !$0.isWhitespace && !$0.isNewline }
    }

    /// The headers as lines, sorted, with every key value shortened: `api-key: sk-abc…7890`.
    public static func headerLines(_ headers: [String: String]) -> [String] {
        headers.keys.sorted { $0.lowercased() < $1.lowercased() }.map { name in
            let value = headers[name] ?? ""
            if name == "anthropic-version" { return "\(name): \(value)" }
            let secret = value.hasPrefix("Bearer ") ? String(value.dropFirst(7)) : value
            let shown = secret.count > 12 ? "\(secret.prefix(6))…\(secret.suffix(4))" : String(repeating: "•", count: secret.count)
            return "\(name): \(value.hasPrefix("Bearer ") ? "Bearer " : "")\(shown)"
        }
    }

    /// "sk-or-…a1b2 · 73 tekens": enough to see which key it is and whether it is complete, without showing it.
    public static func keySummary(_ key: String) -> String? {
        guard !key.isEmpty else { return nil }
        guard key.count > 12 else { return String(localized: "\(key.count) tekens") }
        return String(localized: "\(String(key.prefix(6)))…\(String(key.suffix(4))) · \(key.count) tekens")
    }
}

/// The kind of API a provider speaks.
public enum ProviderAPI: String, Codable, CaseIterable, Sendable {
    /// `POST /chat/completions`: OpenAI, OpenRouter, Ollama, LM Studio, llama-server and most gateways.
    case chatCompletions
    /// `POST /v1/messages`: Anthropic, and gateways that pass requests on to it.
    case anthropicMessages

    /// Anthropic has no transcription API.
    public var transcribes: Bool { self == .chatCompletions }

    /// The API a base URL points at: Anthropic itself, or a gateway path with "anthropic" in it
    /// (`https://gateway.example/anthropic`). Nil when the URL says nothing about it.
    public static func detected(baseURL: String) -> ProviderAPI? {
        guard let url = URL(string: baseURL), let host = url.host else { return nil }
        if host == "api.anthropic.com" || url.pathComponents.contains(where: { $0.lowercased() == "anthropic" }) { return .anthropicMessages }
        if url.pathComponents.contains(where: { ["openai", "chat"].contains($0.lowercased()) }) { return .chatCompletions }
        return nil
    }

    /// The API a preset speaks.
    public static func forPreset(baseURL: String) -> ProviderAPI {
        detected(baseURL: baseURL) ?? .chatCompletions
    }
}
