import Foundation

/// A server with an OpenAI-compatible API: a remote provider (OpenRouter, OpenAI) or a server
/// on your own network (Ollama, LM Studio). Its API key is kept in the Keychain.
public struct Provider: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var baseURL: String

    public init(id: String, name: String, baseURL: String) {
        self.id = id
        self.name = name
        self.baseURL = baseURL
    }

    public var isOpenRouter: Bool { URL(string: baseURL)?.host == "openrouter.ai" }

    /// Cloud providers you can add with one click.
    public static let cloudPresets: [(name: String, baseURL: String)] = [
        ("OpenRouter", "https://openrouter.ai/api/v1"),
        ("OpenAI", "https://api.openai.com/v1"),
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

    /// "sk-or-…a1b2 · 73 tekens": enough to see which key it is and whether it is complete, without showing it.
    public static func keySummary(_ key: String) -> String? {
        guard !key.isEmpty else { return nil }
        guard key.count > 12 else { return String(localized: "\(key.count) tekens") }
        return String(localized: "\(String(key.prefix(6)))…\(String(key.suffix(4))) · \(key.count) tekens")
    }
}
