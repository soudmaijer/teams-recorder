import Foundation

/// The state of a macOS permission the app needs.
public enum PermissionStatus: Equatable {
    case granted
    /// macOS has never asked: requesting shows the system prompt.
    case notAsked
    /// Refused or lost (Accessibility after an update): only System Settings can turn it on.
    case denied
}

/// What the button next to a permission does.
public enum PermissionAction: Equatable {
    case none
    /// Ask macOS, which shows its prompt.
    case request
    /// Remove the stale entry, ask again and open System Settings (Accessibility after an update).
    case repair
    /// Open the permission's page in System Settings.
    case openSettings

    /// Accessibility has no "not asked" state the app can see: anything but granted needs a repair.
    public static func forAccessibility(_ status: PermissionStatus) -> PermissionAction {
        status == .granted ? .none : .repair
    }

    /// macOS shows the notification prompt only once; after a refusal only System Settings helps.
    public static func forNotifications(_ status: PermissionStatus) -> PermissionAction {
        switch status {
        case .granted: .none
        case .notAsked: .request
        case .denied: .openSettings
        }
    }
}
