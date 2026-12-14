import Foundation

/// A version like "0.1.10", compared number by number. A leading "v" is ignored.
public struct AppVersion: Comparable, CustomStringConvertible, Sendable {
    public let parts: [Int]

    public init?(_ text: String) {
        let trimmed = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let parts = trimmed.split(separator: ".").map { Int($0) }
        guard !parts.isEmpty, !parts.contains(nil) else { return nil }
        self.parts = parts.compactMap { $0 }
    }

    public var description: String { parts.map(String.init).joined(separator: ".") }

    public static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) {
            let left = index < lhs.parts.count ? lhs.parts[index] : 0
            let right = index < rhs.parts.count ? rhs.parts[index] : 0
            if left != right { return left < right }
        }
        return false
    }
}

public struct AvailableUpdate: Equatable, Sendable {
    public let version: AppVersion
    public let dmgURL: URL
    /// What the update brings, from the changelog; empty when it could not be read.
    public var notes: [Changelog.Entry] = []
}

/// Finds the newest release without the GitHub API, which allows only 60 requests an hour per
/// network. `github.com/.../releases/latest` redirects to the page of the newest tag, and every
/// release has its DMG at a fixed address.
public enum UpdateCheck {
    public static let latestReleaseURL = URL(string: "https://github.com/soudmaijer/teams-recorder/releases/latest")!

    /// `redirectedURL` is where `latestReleaseURL` led, such as ".../releases/tag/v0.1.23".
    /// Returns the update when that release is newer than the running version.
    public static func availableUpdate(redirectedURL: URL, currentVersion: String) -> AvailableUpdate? {
        let components = redirectedURL.pathComponents
        guard components.count >= 2, components[components.count - 2] == "tag",
              let latest = AppVersion(redirectedURL.lastPathComponent),
              let current = AppVersion(currentVersion),
              current < latest
        else { return nil }
        let version = latest.description
        let dmgURL = URL(string: "https://github.com/soudmaijer/teams-recorder/releases/download/v\(version)/TeamsRecorder-\(version).dmg")!
        return AvailableUpdate(version: latest, dmgURL: dmgURL)
    }
}

/// Whether the app updates itself. On by default.
public struct UpdatePreferences {
    private let defaults: UserDefaults
    private let key = "automaticallyUpdate"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var automaticallyUpdate: Bool {
        get { defaults.object(forKey: key) as? Bool ?? true }
        nonmutating set { defaults.set(newValue, forKey: key) }
    }

    /// Records the running version and tells whether it differs from the version at the previous start.
    /// The first start ever is no update: it returns false.
    public func isFirstStartAfterUpdate(currentVersion: String) -> Bool {
        versionBeforeUpdate(currentVersion: currentVersion) != nil
    }

    /// Records the running version and returns the version of the previous start when it differs.
    /// That version is kept, so "Wat is er nieuw" shows everything since then.
    public func versionBeforeUpdate(currentVersion: String) -> String? {
        let previous = defaults.string(forKey: "lastStartedVersion")
        defaults.set(currentVersion, forKey: "lastStartedVersion")
        guard let previous, previous != currentVersion else { return nil }
        defaults.set(previous, forKey: "updatedFromVersion")
        return previous
    }

    /// The version before the last update, or nil when the app was never updated.
    public var updatedFromVersion: String? { defaults.string(forKey: "updatedFromVersion") }
}
