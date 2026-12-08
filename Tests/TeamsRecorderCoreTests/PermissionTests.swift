import Testing
@testable import TeamsRecorderCore

struct PermissionTests {
    @Test func accessibilitySwitchRepairsOrRemoves() {
        #expect(PermissionAction.forAccessibility(turningOn: true) == .repair)
        #expect(PermissionAction.forAccessibility(turningOn: false) == .remove)
    }

    @Test func notificationsAskOnceThenOpenSettings() {
        #expect(PermissionAction.forNotifications(turningOn: true, status: .notAsked) == .request)
        #expect(PermissionAction.forNotifications(turningOn: true, status: .denied) == .openSettings)
    }

    @Test func notificationsTurnOffInSystemSettings() {
        #expect(PermissionAction.forNotifications(turningOn: false, status: .granted) == .openSettings)
    }
}
