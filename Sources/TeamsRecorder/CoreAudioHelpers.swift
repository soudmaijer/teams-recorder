import CoreAudio
import Foundation

struct CoreAudioError: LocalizedError {
    let status: OSStatus
    let operation: String

    var errorDescription: String? { "\(operation) mislukt (OSStatus \(status))" }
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
    try checkStatus(status, "Lezen van property \(selector)")
    return value
}

func readString(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
    let value: CFString = try readValue(objectID, selector, initial: "" as CFString)
    return value as String
}

func readObjectList(_ objectID: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> [AudioObjectID] {
    var address = globalAddress(selector)
    var size: UInt32 = 0
    try checkStatus(AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size), "Grootte van lijst \(selector)")
    var list = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
    try checkStatus(AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &list), "Lezen van lijst \(selector)")
    return list
}
