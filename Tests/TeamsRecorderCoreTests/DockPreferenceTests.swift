import Foundation
import Testing
@testable import TeamsRecorderCore

struct DockPreferenceTests {
    private func defaults() -> UserDefaults {
        UserDefaults(suiteName: "DockPreferenceTests-\(UUID().uuidString)")!
    }

    @Test func menuBarOnlyWhenNothingIsChosen() {
        #expect(DockPreference.stored(in: defaults()) == false)
    }

    @Test func keepsTheChoice() {
        let store = defaults()
        store.set(true, forKey: DockPreference.key)
        #expect(DockPreference.stored(in: store) == true)
    }
}
