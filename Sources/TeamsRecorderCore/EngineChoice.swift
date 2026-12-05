import Foundation

public enum EngineProvider: String, Codable, CaseIterable, Identifiable {
    case local
    case remote

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .local: "Lokaal"
        case .remote: "Remote"
        }
    }
}

/// One model you can pick for a transcription or summary: where it runs and its name.
public struct EngineChoice: Codable, Hashable, Identifiable {
    public var provider: EngineProvider
    public var model: String

    public init(provider: EngineProvider, model: String) {
        self.provider = provider
        self.model = model
    }

    public var id: String { "\(provider.rawValue):\(model)" }
    public var description: String { "\(provider.label): \(model)" }
}

public struct EngineChoiceGroup: Identifiable, Equatable {
    public let provider: EngineProvider
    public let choices: [EngineChoice]
    public var id: String { provider.rawValue }
}

public enum EngineChoices {
    /// The choices grouped by provider, always Lokaal before Remote, empty groups left out.
    public static func grouped(local: [String], remote: [String]) -> [EngineChoiceGroup] {
        let lists: [(EngineProvider, [String])] = [(.local, local), (.remote, remote)]
        return lists.compactMap { provider, models in
            let unique = models.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.uniqued()
            guard !unique.isEmpty else { return nil }
            return EngineChoiceGroup(provider: provider, choices: unique.map { EngineChoice(provider: provider, model: $0) })
        }
    }

    /// The preferred choice when it is still available, otherwise the first one.
    public static func resolve(_ preferred: EngineChoice, in groups: [EngineChoiceGroup]) -> EngineChoice? {
        let all = groups.flatMap(\.choices)
        return all.contains(preferred) ? preferred : all.first
    }
}

extension Array where Element: Hashable {
    func uniqued() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
