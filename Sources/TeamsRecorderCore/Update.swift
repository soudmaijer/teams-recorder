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

/// The part of a GitHub release (`/releases/latest`) that the updater needs.
public struct GitHubRelease: Decodable, Sendable {
    public struct Asset: Decodable, Sendable {
        public let name: String
        public let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    public let tagName: String
    public let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }
}

public struct AvailableUpdate: Equatable, Sendable {
    public let version: AppVersion
    public let dmgURL: URL
}

public enum UpdateCheck {
    public static let latestReleaseURL = URL(string: "https://api.github.com/repos/soudmaijer/teams-recorder/releases/latest")!

    /// Returns the update when the release is newer than the running version and has a DMG.
    public static func availableUpdate(in releaseJSON: Data, currentVersion: String) throws -> AvailableUpdate? {
        let release = try JSONDecoder().decode(GitHubRelease.self, from: releaseJSON)
        guard let latest = AppVersion(release.tagName),
              let current = AppVersion(currentVersion),
              current < latest,
              let dmg = release.assets.first(where: { $0.name.lowercased().hasSuffix(".dmg") })
        else { return nil }
        return AvailableUpdate(version: latest, dmgURL: dmg.browserDownloadURL)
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
        let previous = defaults.string(forKey: "lastStartedVersion")
        defaults.set(currentVersion, forKey: "lastStartedVersion")
        return previous != nil && previous != currentVersion
    }
}
