import Foundation

/// "Verbinding testen" for a provider: one GET that also checks the API key.
/// OpenRouter answers /models without a key, so there /key is asked, which needs a valid key.
public enum ProviderCheck {
    public enum Outcome: Equatable {
        /// `models` is how many models the server offers, when it said so.
        case connected(models: Int?)
        case unauthorized(status: Int)
        case notFound
        case failed(status: Int)
        case unreachable(String)
        case invalidURL

        public var isSuccess: Bool { if case .connected = self { true } else { false } }

        public var message: String {
            switch self {
            case .connected(let models?): String(localized: "Verbonden · \(models) modellen")
            case .connected(nil): String(localized: "Verbonden, de sleutel werkt")
            case .unauthorized(let status): String(localized: "De API-sleutel wordt geweigerd (fout \(status)). Controleer of hij klopt en nog geldig is.")
            case .notFound: String(localized: "Server bereikt, maar dit adres kent hij niet. Controleer de basis-URL (vaak eindigend op /v1).")
            case .failed(let status): String(localized: "De server antwoordt met fout \(status).")
            case .unreachable(let reason): String(localized: "Server niet bereikbaar: \(reason)")
            case .invalidURL: String(localized: "De basis-URL is ongeldig.")
            }
        }
    }

    /// For Anthropic: a POST to /v1/messages. With `model` (the first summary model of the provider) it is a real
    /// request for one token, because gateways check the key per model. Without one it is an empty request:
    /// Anthropic itself checks the key first, so a working key gives 400 there.
    public static func request(for provider: Provider, apiKey: String, model: String? = nil) -> URLRequest? {
        let trimmed = provider.baseURL.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let base = URL(string: trimmed), let scheme = base.scheme, ["http", "https"].contains(scheme), base.host != nil else { return nil }
        var request: URLRequest
        switch provider.kind(for: model) {
        case .chatCompletions:
            let path = base.host == "openrouter.ai" ? "key" : "models"
            request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 15)
        case .anthropicMessages:
            request = URLRequest(url: AnthropicMessages.url(baseURL: base), timeoutInterval: 15)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = model.map { oneTokenBody(model: $0) } ?? Data("{}".utf8)
        }
        for (name, value) in provider.authHeaders(apiKey: apiKey, model: model) { request.setValue(value, forHTTPHeaderField: name) }
        return request
    }

    static func oneTokenBody(model: String) -> Data {
        let body: [String: Any] = ["model": model, "max_tokens": 1, "messages": [["role": "user", "content": "ping"]]]
        return (try? JSONSerialization.data(withJSONObject: body)) ?? Data("{}".utf8)
    }

    /// The outcome of the answer. The body is only read for the number of models, never shown.
    public static func outcome(status: Int, body: Data, api: ProviderAPI = .chatCompletions) -> Outcome {
        if api == .anthropicMessages && status == 400 { return .connected(models: nil) }
        switch status {
        case 200..<300:
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
            return .connected(models: (json?["data"] as? [Any])?.count)
        case 401, 403: return .unauthorized(status: status)
        case 404: return .notFound
        default: return .failed(status: status)
        }
    }
}
