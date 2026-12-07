import CoreAudio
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

func readObjectList(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> [AudioObjectID] {
    var address = globalAddress(selector)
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
