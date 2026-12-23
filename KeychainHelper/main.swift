// Reads and writes the secrets of Teams Recorder in the login Keychain.
//
// FROZEN: do not change this file or rebuild the binary without a strong reason. Without an Apple developer
// team, macOS ties "Always Allow" to the exact program that asks. The app changes with every update, this
// helper does not, so the permission stays. Every rebuild makes macOS ask all users again.
//
//   TeamsRecorderKeychain read <account>     prints the secret
//   TeamsRecorderKeychain write <account>    takes the secret from standard input; empty clears it
//
// Exit codes: 0 done, 1 not found, 2 wrong use, 3 the caller is not Teams Recorder, 4 the Keychain refused.
import Foundation
import Security

let service = "nl.sourcelabs.teamsrecorder.keys"
/// Where the app itself kept its secrets before this helper. Those items ask for permission once more.
let oldService = "nl.sourcelabs.teamsrecorder"
/// Stands for "no secret". No key holds a zero byte.
let cleared = Data([0])
let appIdentifier = "nl.sourcelabs.teamsrecorder"

/// Only the app signed with the same certificate as this helper may ask: any program can start this one.
func callerIsTeamsRecorder() -> Bool {
    var selfCode: SecCode?, staticSelf: SecStaticCode?, info: CFDictionary?
    guard SecCodeCopySelf([], &selfCode) == errSecSuccess, let selfCode,
          SecCodeCopyStaticCode(selfCode, [], &staticSelf) == errSecSuccess, let staticSelf,
          SecCodeCopySigningInformation(staticSelf, SecCSFlags(rawValue: kSecCSSigningInformation), &info) == errSecSuccess,
          let certificate = ((info as? [String: Any])?[kSecCodeInfoCertificates as String] as? [SecCertificate])?.first
    else { return false }
    var requirement: SecRequirement?
    let hash = sha1(SecCertificateCopyData(certificate) as Data)
    guard SecRequirementCreateWithString("identifier \"\(appIdentifier)\" and certificate leaf = H\"\(hash)\"" as CFString, [], &requirement) == errSecSuccess,
          let requirement else { return false }
    var caller: SecCode?
    let attributes = [kSecGuestAttributePid as String: getppid()] as CFDictionary
    guard SecCodeCopyGuestWithAttributes(nil, attributes, [], &caller) == errSecSuccess, let caller else { return false }
    return SecCodeCheckValidity(caller, [], requirement) == errSecSuccess
}

func query(_ service: String, _ account: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account]
}

func read(_ service: String, _ account: String) -> (OSStatus, Data?) {
    var request = query(service, account)
    request[kSecReturnData as String] = true
    var item: CFTypeRef?
    let status = SecItemCopyMatching(request as CFDictionary, &item)
    return (status, item as? Data)
}

/// Updates in place: deleting and adding again can fail halfway, and lose the secret.
func save(_ secret: Data, _ account: String) -> OSStatus {
    let updated = SecItemUpdate(query(service, account) as CFDictionary, [kSecValueData as String: secret] as CFDictionary)
    guard updated == errSecItemNotFound else { return updated }
    var item = query(service, account)
    item[kSecValueData as String] = secret
    return SecItemAdd(item as CFDictionary, nil)
}

func finish(_ status: OSStatus) -> Never {
    exit(status == errSecSuccess ? 0 : status == errSecItemNotFound ? 1 : 4)
}

let arguments = CommandLine.arguments
guard arguments.count == 3 else { exit(2) }
guard callerIsTeamsRecorder() else { exit(3) }
let account = arguments[2]

switch arguments[1] {
case "read":
    var (status, secret) = read(service, account)
    if status == errSecItemNotFound {
        (status, secret) = read(oldService, account)
        // Kept under the helper's own name from now on. The old item only goes once the new one can be read back.
        if status == errSecSuccess, let found = secret, save(found, account) == errSecSuccess, read(service, account).1 == found {
            SecItemDelete(query(oldService, account) as CFDictionary)
        }
    }
    guard status == errSecSuccess, let secret else { finish(status) }
    if secret.isEmpty || secret == cleared { finish(errSecItemNotFound) }
    FileHandle.standardOutput.write(secret)
    finish(status)
case "write":
    let secret = FileHandle.standardInput.readDataToEndOfFile()
    // A cleared secret is overwritten with a mark: macOS refuses a real delete once the helper was copied by an
    // update, and ignores an empty value. The mark also keeps the old item from coming back.
    let status = save(secret.isEmpty ? cleared : secret, account)
    if status == errSecSuccess { SecItemDelete(query(oldService, account) as CFDictionary) }
    finish(status)
default:
    exit(2)
}
