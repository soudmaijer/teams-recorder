import Foundation

/// The state of a macOS permission the app needs.
public enum PermissionStatus: Equatable {
    case granted
    /// macOS has never asked: requesting shows the system prompt.
    case notAsked
    /// Refused or lost (Accessibility after an update): only System Settings can turn it on.
    case denied
}

/// What flipping the switch of a permission does. The switch always shows the real status.
public enum PermissionAction: Equatable {
    /// Ask macOS, which shows its prompt.
    case request
    /// Remove the stale entry, ask again and open System Settings (Accessibility after an update).
    case repair
    /// Remove the app's entry, which turns the permission off.
    case remove
    /// Open the permission's page in System Settings.
    case openSettings

    /// The app can remove its own Accessibility entry; turning on always repairs, because a stale entry looks the same.
    public static func forAccessibility(turningOn: Bool) -> PermissionAction {
        turningOn ? .repair : .remove
    }

    /// macOS shows the notification prompt only once. After that, and to turn notifications off, only System Settings helps.
    public static func forNotifications(turningOn: Bool, status: PermissionStatus) -> PermissionAction {
        turningOn && status == .notAsked ? .request : .openSettings
    }
}
