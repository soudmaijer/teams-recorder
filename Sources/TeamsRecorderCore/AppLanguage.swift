import Foundation

/// The language of the user interface: the macOS language of this app (Dutch or English).
/// Dutch is the development language and the fallback.
public enum AppLanguage {
    public static let dutch = "nl"
    public static let english = "en"

    public static var current: String {
        Bundle.main.preferredLocalizations.first ?? dutch
    }
}
