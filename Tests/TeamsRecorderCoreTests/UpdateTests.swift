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

    private func release(tag: String, assets: [String]) -> Data {
        let list = assets.map { #"{"name":"\#($0)","browser_download_url":"https://example.com/\#($0)"}"# }
        return Data(#"{"tag_name":"\#(tag)","assets":[\#(list.joined(separator: ","))]}"#.utf8)
    }

    @Test func findsNewerReleaseWithDMG() throws {
        let update = try UpdateCheck.availableUpdate(in: release(tag: "v0.1.1", assets: ["notes.txt", "TeamsRecorder-0.1.1.dmg"]), currentVersion: "0.1.0")
        #expect(update?.version.description == "0.1.1")
        #expect(update?.dmgURL.absoluteString == "https://example.com/TeamsRecorder-0.1.1.dmg")
    }

    @Test func ignoresSameOrOlderRelease() throws {
        #expect(try UpdateCheck.availableUpdate(in: release(tag: "v0.1.0", assets: ["a.dmg"]), currentVersion: "0.1.0") == nil)
        #expect(try UpdateCheck.availableUpdate(in: release(tag: "v0.0.9", assets: ["a.dmg"]), currentVersion: "0.1.0") == nil)
    }

    @Test func ignoresReleaseWithoutDMG() throws {
        #expect(try UpdateCheck.availableUpdate(in: release(tag: "v0.2.0", assets: ["a.zip"]), currentVersion: "0.1.0") == nil)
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
