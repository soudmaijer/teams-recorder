import Foundation

/// One model you can pick for a transcription or summary: where it runs (this Mac or a provider) and its name.
public struct EngineChoice: Codable, Hashable, Identifiable, Sendable {
    /// The source of models that run on this Mac itself.
    public static let localSource = "local"

    /// `localSource`, or the ID of a provider.
    public var source: String
    public var model: String

    public init(source: String, model: String) {
        self.source = source
        self.model = model
    }

    public static func local(_ model: String) -> EngineChoice {
        EngineChoice(source: localSource, model: model)
    }

    public var isLocal: Bool { source == Self.localSource }
    public var id: String { "\(source):\(model)" }

    enum CodingKeys: String, CodingKey {
        case source, model
        /// Before providers existed, a choice was "local" or "remote".
        case provider
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        model = try container.decode(String.self, forKey: .model)
        source = try container.decodeIfPresent(String.self, forKey: .source)
            ?? container.decode(String.self, forKey: .provider)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(source, forKey: .source)
        try container.encode(model, forKey: .model)
    }
}

/// The models of one source, under its name in a picker.
public struct EngineChoiceGroup: Identifiable, Equatable {
    public let source: String
    public let title: String
    public let choices: [EngineChoice]
    public var id: String { source }
}

public enum EngineChoices {
    /// Prefix in the label stored with a transcript or summary. Not localized: EngineLabel parses it.
    public static let localTitle = "Lokaal"
    /// Group title in pickers: these models run inside the app, not at a provider.
    public static var localGroupTitle: String { String(localized: "Lokaal (ingebouwd)") }

    /// Lokaal first, then each provider in the order of Settings. Empty groups, blanks and duplicates are left out.
    public static func grouped(local: [String], providers: [(Provider, [String])]) -> [EngineChoiceGroup] {
        let sources = [(EngineChoice.localSource, localGroupTitle, local)] + providers.map { ($0.0.id, $0.0.name, $0.1) }
        return sources.compactMap { source, title, models in
            let unique = models.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.uniqued()
            guard !unique.isEmpty else { return nil }
            return EngineChoiceGroup(source: source, title: title, choices: unique.map { EngineChoice(source: source, model: $0) })
        }
    }

    /// The preferred choice when it is still available, otherwise the first one.
    public static func resolve(_ preferred: EngineChoice, in groups: [EngineChoiceGroup]) -> EngineChoice? {
        let all = groups.flatMap(\.choices)
        return all.contains(preferred) ? preferred : all.first
    }

    /// "Lokaal: small" or "OpenRouter: openai/whisper-1", as stored with a transcript or summary.
    public static func label(for choice: EngineChoice, providers: [Provider]) -> String {
        let name = choice.isLocal ? localTitle : providers.first { $0.id == choice.source }?.name ?? choice.source
        return "\(name): \(choice.model)"
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
