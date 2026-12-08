import Testing
@testable import TeamsRecorderCore

struct PermissionTests {
    @Test func accessibilityNeedsRepairUnlessGranted() {
        #expect(PermissionAction.forAccessibility(.granted) == .none)
        #expect(PermissionAction.forAccessibility(.denied) == .repair)
        #expect(PermissionAction.forAccessibility(.notAsked) == .repair)
    }

    @Test func notificationsAskOnceThenOpenSettings() {
        #expect(PermissionAction.forNotifications(.granted) == .none)
        #expect(PermissionAction.forNotifications(.notAsked) == .request)
        #expect(PermissionAction.forNotifications(.denied) == .openSettings)
    }
}
