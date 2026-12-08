import Foundation
import Testing
@testable import TeamsRecorderCore

struct AppThemeTests {
    private func defaults() -> UserDefaults {
        let name = "AppThemeTests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func followsMacOSWhenNothingIsChosen() {
        #expect(AppTheme.stored(in: defaults()) == .system)
    }

    @Test func keepsTheChoice() {
        let store = defaults()
        store.set(AppTheme.dark.rawValue, forKey: AppTheme.key)
        #expect(AppTheme.stored(in: store) == .dark)
    }

    @Test func anUnknownValueFollowsMacOS() {
        let store = defaults()
        store.set("purple", forKey: AppTheme.key)
        #expect(AppTheme.stored(in: store) == .system)
    }
}
