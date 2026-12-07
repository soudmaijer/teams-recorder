import Foundation
import Testing
@testable import TeamsRecorderCore

struct UpdateTests {
    @Test func comparesVersionsNumberByNumber() {
        #expect(AppVersion("0.1.9")! < AppVersion("0.1.10")!)
        #expect(AppVersion("v0.2")! > AppVersion("0.1.99")!)
        #expect(!(AppVersion("1.0")! < AppVersion("1.0.0")!))
    }

    @Test func rejectsTextThatIsNoVersion() {
        #expect(AppVersion("latest") == nil)
        #expect(AppVersion("") == nil)
    }

    private func page(_ path: String) -> URL {
        URL(string: "https://github.com/soudmaijer/teams-recorder\(path)")!
    }

    @Test func findsNewerReleaseFromTheRedirect() {
        let update = UpdateCheck.availableUpdate(redirectedURL: page("/releases/tag/v0.1.23"), currentVersion: "0.1.21")
        #expect(update?.version.description == "0.1.23")
        #expect(update?.dmgURL.absoluteString == "https://github.com/soudmaijer/teams-recorder/releases/download/v0.1.23/TeamsRecorder-0.1.23.dmg")
    }

    @Test func ignoresSameOrOlderRelease() {
        #expect(UpdateCheck.availableUpdate(redirectedURL: page("/releases/tag/v0.1.0"), currentVersion: "0.1.0") == nil)
        #expect(UpdateCheck.availableUpdate(redirectedURL: page("/releases/tag/v0.0.9"), currentVersion: "0.1.0") == nil)
    }

    @Test func ignoresARedirectWithoutATag() {
        // Without releases, GitHub redirects to the list of releases.
        #expect(UpdateCheck.availableUpdate(redirectedURL: page("/releases"), currentVersion: "0.1.0") == nil)
    }

    @Test func updatesAutomaticallyByDefault() {
        let defaults = UserDefaults(suiteName: "UpdateTests-\(UUID())")!
        let preferences = UpdatePreferences(defaults: defaults)
        #expect(preferences.automaticallyUpdate)
        preferences.automaticallyUpdate = false
        #expect(!UpdatePreferences(defaults: defaults).automaticallyUpdate)
    }

    @Test func detectsFirstStartAfterUpdate() {
        let preferences = UpdatePreferences(defaults: UserDefaults(suiteName: "UpdateTests-\(UUID())")!)
        #expect(!preferences.isFirstStartAfterUpdate(currentVersion: "0.1.5"))
        #expect(!preferences.isFirstStartAfterUpdate(currentVersion: "0.1.5"))
        #expect(preferences.isFirstStartAfterUpdate(currentVersion: "0.1.6"))
        #expect(!preferences.isFirstStartAfterUpdate(currentVersion: "0.1.6"))
    }
}
