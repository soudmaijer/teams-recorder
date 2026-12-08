import Foundation

/// The look of the app: follow macOS, or always dark or light.
public enum AppTheme: String, CaseIterable, Identifiable, Sendable {
    case system, dark, light

    public static let key = "appTheme"

    public var id: String { rawValue }

    /// The stored choice; an unknown or missing value follows macOS.
    public static func stored(in defaults: UserDefaults = .standard) -> AppTheme {
        defaults.string(forKey: key).flatMap(AppTheme.init(rawValue:)) ?? .system
    }
}
