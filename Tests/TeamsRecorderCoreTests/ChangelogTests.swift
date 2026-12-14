import Foundation
import Testing
@testable import TeamsRecorderCore

struct ChangelogTests {
    private let markdown = """
        # Changelog

        ## 0.8.0 (2026-12-14)

        - Deelnemers met hun antwoord.
        - Beschrijving van de uitnodiging.

        ## 0.7.1 (2026-12-14)

        - Modellen verwijderen.

        ## 0.3 (2026-11-01)

        - Oud.
        """

    @Test func readsVersionsDatesAndItems() {
        let entries = Changelog.parse(markdown)
        #expect(entries.map(\.version.description) == ["0.8.0", "0.7.1", "0.3"])
        #expect(entries[0].date == "2026-12-14")
        #expect(entries[0].items == ["Deelnemers met hun antwoord.", "Beschrijving van de uitnodiging."])
    }

    @Test func updateShowsEverythingSinceTheRunningVersion() throws {
        let from = try #require(AppVersion("0.3"))
        let to = try #require(AppVersion("0.8.0"))
        let entries = Changelog.entries(Changelog.parse(markdown), after: from, upTo: to)
        #expect(entries.map(\.version.description) == ["0.8.0", "0.7.1"])
    }

    @Test func releaseNotesHaveTheBulletsAndALink() throws {
        let version = try #require(AppVersion("0.7.1"))
        let notes = try #require(Changelog.releaseNotes(for: version, in: markdown))
        #expect(notes.hasPrefix("- Modellen verwijderen.\n\nAlle wijzigingen: [CHANGELOG.md]("))
        let unknown = try #require(AppVersion("9.9.9"))
        #expect(Changelog.releaseNotes(for: unknown, in: markdown) == nil)
    }

    @Test func dialogTextNamesEachVersion() {
        let text = Changelog.text(Array(Changelog.parse(markdown).prefix(1)))
        #expect(text.contains("0.8.0"))
        #expect(text.contains("• Deelnemers met hun antwoord."))
    }

    @Test func theRealChangelogHasEveryReleaseAndThisVersion() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("CHANGELOG.md")
        let entries = Changelog.parse(try String(contentsOf: url, encoding: .utf8))
        #expect(entries.count >= 89)
        #expect(entries.allSatisfy { !$0.items.isEmpty })
        #expect(entries.first?.version == AppVersion("0.8.0") || entries.first.map { AppVersion("0.8.0")! < $0.version } == true)
    }
}

struct UpdatedFromVersionTests {
    @Test func remembersTheVersionBeforeTheUpdate() throws {
        let defaults = try #require(UserDefaults(suiteName: "changelog-test-\(UUID().uuidString)"))
        let preferences = UpdatePreferences(defaults: defaults)
        #expect(preferences.versionBeforeUpdate(currentVersion: "0.7.1") == nil)
        #expect(preferences.versionBeforeUpdate(currentVersion: "0.8.0") == "0.7.1")
        #expect(preferences.versionBeforeUpdate(currentVersion: "0.8.0") == nil)
        #expect(preferences.updatedFromVersion == "0.7.1")
    }
}
