import Foundation

/// Whether the app shows an icon in the Dock and in Cmd-Tab. Off by default: the app lives in the menu bar.
public enum DockPreference {
    public static let key = "showsInDock"

    public static func stored(in defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }
}
