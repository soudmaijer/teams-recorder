import CoreAudio
import TeamsRecorderCore
import Foundation

struct CoreAudioError: LocalizedError {
    let status: OSStatus
    let operation: String

    var errorDescription: String? { String(localized: "\(operation) mislukt (OSStatus \(Int(status)))") }
}

func checkStatus(_ status: OSStatus, _ operation: String) throws {
    guard status == noErr else { throw CoreAudioError(status: status, operation: operation) }
}

func globalAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
}

func readValue<T>(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector, initial: T) throws -> T {
    var address = globalAddress(selector)
    var value = initial
    var size = UInt32(MemoryLayout<T>.size)
    let status = withUnsafeMutablePointer(to: &value) { pointer in
        AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, pointer)
    }
    try checkStatus(status, String(localized: "Lezen van property \(Int(selector))"))
    return value
}

func readString(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
    let value: CFString = try readValue(objectID, selector, initial: "" as CFString)
    return value as String
}

func readObjectList(
    _ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector, scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
) throws -> [AudioObjectID] {
    var address = globalAddress(selector)
    address.mScope = scope
    var size: UInt32 = 0
    try checkStatus(AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size), String(localized: "Grootte van lijst \(Int(selector))"))
    var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    try checkStatus(AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &list), String(localized: "Lezen van lijst \(Int(selector))"))
    return list
}

enum AudioDevices {
    /// The name of the default input device, such as "MacBook Pro Microphone" or "AirPods".
    static func defaultInputName() -> String? {
        guard let device: AudioObjectID = try? readValue(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, initial: AudioObjectID(0)
        ) else { return nil }
        return try? readString(device, kAudioObjectPropertyName)
    }
}

extension AudioDevices {
    /// All devices that can record, except aggregate devices such as the one the Teams recording makes.
    static func inputDevices() -> [(id: AudioObjectID, device: InputDevice)] {
        guard let all = try? readObjectList(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDevices) else { return [] }
        let teamsInputs = teamsInputDevices()
        return all.compactMap { id in
            guard hasInput(id),
                  let transport: UInt32 = try? readValue(id, kAudioDevicePropertyTransportType, initial: UInt32(0)),
                  transport != kAudioDeviceTransportTypeAggregate,
                  let uid = try? readString(id, kAudioDevicePropertyDeviceUID)
            else { return nil }
            let name = (try? readString(id, kAudioObjectPropertyName)) ?? uid
            // A virtual device such as "Microsoft Teams Audio" is not a microphone. It can be chosen
            // by hand, never automatically.
            let isUsedByTeams = teamsInputs.contains(id) && transport != kAudioDeviceTransportTypeVirtual
            return (id, InputDevice(uid: uid, name: name, isUsedByTeams: isUsedByTeams))
        }
    }

    /// The devices Teams records from. macOS lists the audio devices of every process; during a call
    /// Teams records in its helper process "com.microsoft.teams2.modulehost".
    static func teamsInputDevices() -> Set<AudioObjectID> {
        guard let processes = try? readObjectList(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList) else { return [] }
        var devices = Set<AudioObjectID>()
        for process in processes {
            guard let bundleID = try? readString(process, kAudioProcessPropertyBundleID),
                  bundleID.hasPrefix("com.microsoft.teams") else { continue }
            devices.formUnion((try? readObjectList(process, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeInput)) ?? [])
        }
        return devices
    }

    static func defaultInputUID() -> String? {
        guard let device: AudioObjectID = try? readValue(
            AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice, initial: AudioObjectID(0)
        ) else { return nil }
        return try? readString(device, kAudioDevicePropertyDeviceUID)
    }

    private static func hasInput(_ id: AudioObjectID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }
}

extension Notification.Name {
    /// Posted when you choose another microphone, so a running recording switches at once.
    static let microphoneChoiceChanged = Notification.Name("microphoneChoiceChanged")
}
