import Foundation

public enum TeamsWindowTitle {
    /// Titles of Teams windows that are not a meeting.
    static let genericTitles: Set<String> = [
        "", "microsoft teams", "teams", "chat", "activiteit", "activity", "agenda", "calendar",
        "oproepen", "calls", "bestanden", "files", "apps", "meldingen", "notifications",
        "deelnemen aan vergadering", "join meeting",
        "compacte weergave van vergadering", "compact meeting view",
        // The default subject Teams gives a meeting, also shown as the window title of such a call.
        "microsoft teams-vergadering", "microsoft teams meeting",
    ]

    /// The meeting title among the titles of the open Teams windows, if any.
    /// Teams adds suffixes like " | Microsoft Teams"; those are removed.
    public static func meetingTitle(from windowTitles: [String]) -> String? {
        windowTitles
            .map(clean)
            .first { !genericTitles.contains($0.lowercased()) }
    }

    /// Whether a title is a Teams screen rather than a meeting.
    static func isGeneric(_ title: String) -> Bool {
        genericTitles.contains(title.trimmingCharacters(in: .whitespaces).lowercased())
    }

    static func clean(_ title: String) -> String {
        let parts = title.components(separatedBy: " | ")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !genericTitles.contains($0.lowercased()) }
        return parts.first ?? ""
    }
}
