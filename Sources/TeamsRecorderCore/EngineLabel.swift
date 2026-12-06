import Foundation

/// A stored engine label such as "Lokaal: large-v3-turbo" or "OpenRouter: openai/whisper-1",
/// split into where it ran and which model it used.
public struct EngineLabel: Equatable, Sendable {
    /// Provider name, or nil when the model ran on this Mac.
    public let provider: String?
    public let model: String

    public init(_ label: String) {
        guard let range = label.range(of: ": ") else {
            provider = nil
            model = label
            return
        }
        let source = String(label[..<range.lowerBound])
        provider = source == EngineChoices.localTitle ? nil : source
        model = String(label[range.upperBound...])
    }

    /// "op deze Mac" or "via OpenRouter".
    public var place: String {
        provider.map { String(localized: "via \($0)") } ?? String(localized: "op deze Mac")
    }
}
