import Foundation

/// A device that can record sound, such as the MacBook microphone or a Bluetooth headset.
public struct InputDevice: Equatable, Sendable, Identifiable {
    public let uid: String
    public let name: String
    /// True while Teams records from it.
    public let isUsedByTeams: Bool

    public var id: String { uid }

    public init(uid: String, name: String, isUsedByTeams: Bool) {
        self.uid = uid
        self.name = name
        self.isUsedByTeams = isUsedByTeams
    }
}

/// Which microphone the recording uses: the one you chose, else the one Teams uses.
///
/// Teams picks its own microphone, separate from the macOS input setting. macOS reports per app
/// which devices it records from, so the recording follows Teams when you switch in a call.
public enum MicrophoneSelection {
    /// - Parameters:
    ///   - preferredUID: the device chosen in the settings; nil or empty means automatic.
    ///   - currentUID: the device the recording uses now.
    ///   - defaultUID: the macOS input device.
    public static func choose(devices: [InputDevice], preferredUID: String?, currentUID: String?, defaultUID: String?) -> String? {
        if let preferredUID, !preferredUID.isEmpty, devices.contains(where: { $0.uid == preferredUID }) {
            return preferredUID
        }
        if let usedByTeams = devices.first(where: \.isUsedByTeams) {
            return usedByTeams.uid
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

    /// Whether the microphone runs Apple's voice processing, which takes the speaker sound out of it. On by default.
    public static let echoCancellationKey = "microphoneEchoCancellation"

    public var echoCancellation: Bool {
        defaults.object(forKey: Self.echoCancellationKey) as? Bool ?? true
    }
}
