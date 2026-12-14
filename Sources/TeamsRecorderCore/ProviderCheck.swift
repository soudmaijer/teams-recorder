import Foundation

/// "Verbinding testen" for a provider: one GET that also checks the API key.
/// OpenRouter answers /models without a key, so there /key is asked, which needs a valid key.
public enum ProviderCheck {
    public enum Outcome: Equatable {
        /// `models` is how many models the server offers, when it said so.
        case connected(models: Int?)
        case unauthorized
        case notFound
        case failed(status: Int)
        case unreachable(String)
        case invalidURL

        public var isSuccess: Bool { if case .connected = self { true } else { false } }

        public var message: String {
            switch self {
            case .connected(let models?): String(localized: "Verbonden · \(models) modellen")
            case .connected(nil): String(localized: "Verbonden, de sleutel werkt")
            case .unauthorized: String(localized: "De API-sleutel wordt geweigerd. Controleer of hij klopt en nog geldig is.")
            case .notFound: String(localized: "Server bereikt, maar dit adres kent hij niet. Controleer de basis-URL (vaak eindigend op /v1).")
            case .failed(let status): String(localized: "De server antwoordt met fout \(status).")
            case .unreachable(let reason): String(localized: "Server niet bereikbaar: \(reason)")
            case .invalidURL: String(localized: "De basis-URL is ongeldig.")
            }
        }
    }

    public static func request(baseURL: String, apiKey: String) -> URLRequest? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let base = URL(string: trimmed), let scheme = base.scheme, ["http", "https"].contains(scheme), base.host != nil else { return nil }
        let path = base.host == "openrouter.ai" ? "key" : "models"
        var request = URLRequest(url: base.appendingPathComponent(path), timeoutInterval: 15)
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        return request
    }

    /// The outcome of the answer. The body is only read for the number of models, never shown.
    public static func outcome(status: Int, body: Data) -> Outcome {
        switch status {
        case 200..<300:
            let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
            return .connected(models: (json?["data"] as? [Any])?.count)
        case 401, 403: return .unauthorized
        case 404: return .notFound
        default: return .failed(status: status)
        }
    }
}
