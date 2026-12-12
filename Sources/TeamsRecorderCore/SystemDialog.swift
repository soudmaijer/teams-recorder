import Foundation

/// Whether a system call probably showed a dialog, such as the Keychain asking for your password.
/// Such a call normally takes milliseconds; one that waited for you took far longer.
public enum SystemDialog {
    public static let threshold: TimeInterval = 0.5

    public static func probablyShown(callDuration: TimeInterval) -> Bool {
        callDuration >= threshold
    }
}
