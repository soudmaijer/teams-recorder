import CoreAudio
import Foundation

/// Finds the Core Audio process objects that belong to Microsoft Teams.
enum TeamsAudioProcesses {
    /// The app and its helper processes: their identifiers start with that of the app.
    static let bundleIDPrefix = TeamsWindowReader.bundleID

    struct Process {
        let objectID: AudioObjectID
        let bundleID: String
        let isRunningInput: Bool
    }

    static func current() throws -> [Process] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        return try readObjectList(system, kAudioHardwarePropertyProcessObjectList).compactMap { objectID in
            guard let bundleID = try? readString(objectID, kAudioProcessPropertyBundleID),
                  bundleID.hasPrefix(bundleIDPrefix)
            else { return nil }
            let runningInput: UInt32 = (try? readValue(objectID, kAudioProcessPropertyIsRunningInput, initial: UInt32(0))) ?? 0
            return Process(objectID: objectID, bundleID: bundleID, isRunningInput: runningInput != 0)
        }
    }

    static func teamsUsesMicrophone() -> Bool {
        ((try? current()) ?? []).contains { $0.isRunningInput }
    }
}
