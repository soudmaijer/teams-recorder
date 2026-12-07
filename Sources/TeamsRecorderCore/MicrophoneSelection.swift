import Foundation

/// A device that can record sound, such as the MacBook microphone or a Bluetooth headset.
public struct InputDevice: Equatable, Sendable, Identifiable {
    public let uid: String
    public let name: String
    /// True while some app, such as Teams, records from it.
    public let isInUse: Bool

    public var id: String { uid }

    public init(uid: String, name: String, isInUse: Bool) {
        self.uid = uid
        self.name = name
        self.isInUse = isInUse
    }
}

/// Which microphone the recording uses: the one you chose, else the one Teams uses.
///
/// Teams picks its own microphone, separate from the macOS input setting. Which device Teams
/// uses is not known directly, but macOS reports which devices are in use by some app.
public enum MicrophoneSelection {
    /// - Parameters:
    ///   - preferredUID: the device chosen in the settings; nil or empty means automatic.
    ///   - currentUID: the device the recording uses now, which is in use because of the recording itself.
    ///   - defaultUID: the macOS input device.
    public static func choose(devices: [InputDevice], preferredUID: String?, currentUID: String?, defaultUID: String?) -> String? {
        if let preferredUID, !preferredUID.isEmpty, devices.contains(where: { $0.uid == preferredUID }) {
            return preferredUID
        }
        if let inUseByTeams = devices.first(where: { $0.isInUse && $0.uid != currentUID }) {
            return inUseByTeams.uid
        }
        if let currentUID, devices.contains(where: { $0.uid == currentUID }) {
            return currentUID
        }
        if let defaultUID, devices.contains(where: { $0.uid == defaultUID }) {
            return defaultUID
        }
        return devices.first?.uid
    }
}

/// The microphone chosen in the settings. Empty means automatic.
public struct MicrophonePreference {
    public static let key = "microphoneDeviceUID"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var deviceUID: String? {
        let value = defaults.string(forKey: Self.key) ?? ""
        return value.isEmpty ? nil : value
    }
}
