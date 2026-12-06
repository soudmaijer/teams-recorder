import Foundation
import Testing
@testable import TeamsRecorderCore

struct LanguagePreferenceTests {
    let domain = "test.languagepreference.\(UUID().uuidString)"

    @Test func savedChoiceIsLoadedAgain() throws {
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }

        LanguagePreference.english.save(to: defaults)
        #expect(LanguagePreference.load(from: defaults, domain: domain) == .english)
        #expect(defaults.persistentDomain(forName: domain)?["AppleLanguages"] as? [String] == ["en"])
    }

    @Test func systemRemovesTheOverride() throws {
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }

        LanguagePreference.dutch.save(to: defaults)
        LanguagePreference.system.save(to: defaults)
        #expect(LanguagePreference.load(from: defaults, domain: domain) == .system)
        #expect(defaults.persistentDomain(forName: domain)?["AppleLanguages"] == nil)
    }

    @Test func nothingStoredFollowsMacOS() throws {
        let defaults = try #require(UserDefaults(suiteName: domain))
        #expect(LanguagePreference.load(from: defaults, domain: domain) == .system)
    }
}
