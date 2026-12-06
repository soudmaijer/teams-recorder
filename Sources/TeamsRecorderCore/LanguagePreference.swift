import Foundation

/// The language chosen in Settings. Stored as the app's own `AppleLanguages`,
/// which macOS reads at launch, so a change takes effect after a restart.
public enum LanguagePreference: String, CaseIterable, Identifiable, Sendable {
    case system
    case dutch
    case english

    public var id: String { rawValue }

    static let key = "AppleLanguages"

    /// The `AppleLanguages` value for this choice, or nil to follow macOS.
    public var appleLanguages: [String]? {
        switch self {
        case .system: nil
        case .dutch: [AppLanguage.dutch]
        case .english: [AppLanguage.english]
        }
    }

    /// Reads only the app's own domain, so the macOS language list does not count as a choice.
    public static func load(from defaults: UserDefaults, domain: String) -> LanguagePreference {
        let languages = defaults.persistentDomain(forName: domain)?[key] as? [String]
        return allCases.first { $0.appleLanguages != nil && $0.appleLanguages == languages } ?? .system
    }

    public func save(to defaults: UserDefaults) {
        if let appleLanguages {
            defaults.set(appleLanguages, forKey: Self.key)
        } else {
            defaults.removeObject(forKey: Self.key)
        }
    }
}
