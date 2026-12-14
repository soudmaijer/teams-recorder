import Foundation

/// CHANGELOG.md: one "## 1.2.3 (2026-12-14)" heading per version, newest first, with bullets below it.
public enum Changelog {
    public struct Entry: Equatable, Sendable {
        public let version: AppVersion
        public let date: String?
        public let items: [String]
    }

    /// Read without the GitHub API (60 requests an hour), from the file on main.
    public static let rawURL = URL(string: "https://raw.githubusercontent.com/soudmaijer/teams-recorder/main/CHANGELOG.md")!
    public static let pageURL = URL(string: "https://github.com/soudmaijer/teams-recorder/blob/main/CHANGELOG.md")!

    public static func parse(_ markdown: String) -> [Entry] {
        var entries: [Entry] = []
        var version: AppVersion?
        var date: String?
        var items: [String] = []
        func finish() {
            if let version { entries.append(Entry(version: version, date: date, items: items)) }
        }
        for line in markdown.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("## ") {
                finish()
                let heading = trimmed.dropFirst(3).split(separator: " ", maxSplits: 1)
                version = heading.first.flatMap { AppVersion(String($0)) }
                date = heading.count > 1 ? heading[1].trimmingCharacters(in: CharacterSet(charactersIn: "() ")) : nil
                items = []
            } else if version != nil, trimmed.hasPrefix("- ") {
                items.append(String(trimmed.dropFirst(2)))
            }
        }
        finish()
        return entries
    }

    /// The entries after `from` up to and including `to`, newest first: what an update brings.
    public static func entries(_ entries: [Entry], after from: AppVersion, upTo to: AppVersion) -> [Entry] {
        entries.filter { from < $0.version && !(to < $0.version) }.sorted { $1.version < $0.version }
    }

    /// The text of one version, for the GitHub release.
    public static func releaseNotes(for version: AppVersion, in markdown: String) -> String? {
        guard let entry = parse(markdown).first(where: { $0.version == version }), !entry.items.isEmpty else { return nil }
        return entry.items.map { "- " + $0 }.joined(separator: "\n")
            + "\n\n" + "Alle wijzigingen: [CHANGELOG.md](\(pageURL.absoluteString))"
    }

    /// Plain text for a dialog: per version a line with the number, then its bullets.
    public static func text(_ entries: [Entry]) -> String {
        entries.map { entry in
            ([String(localized: "Versie \(entry.version.description)")] + entry.items.map { "• " + $0.replacingOccurrences(of: "`", with: "") })
                .joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
}
