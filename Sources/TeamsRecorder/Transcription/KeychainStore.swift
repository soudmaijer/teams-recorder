import AppKit
import Foundation
import Security
import TeamsRecorderCore

/// Stores secrets (API keys) in the login Keychain.
///
/// Through a small helper program in the app that never changes: macOS ties "Always Allow" to the exact program,
/// so with the app itself every update asked again. See `KeychainHelper/main.swift`.
enum KeychainStore {
    static func read(_ account: String) -> String? {
        let started = Date()
        let secret = KeychainHelper.run("read", account) ?? DirectKeychain.read(account)
        if SystemDialog.probablyShown(callDuration: Date().timeIntervalSince(started)) { bringWindowBack() }
        return secret.data.flatMap { String(data: $0, encoding: .utf8) }
    }

    static func write(_ value: String, for account: String) {
        let result = KeychainHelper.run("write", account, input: Data(value.utf8)) ?? DirectKeychain.write(value, for: account)
        guard !result.succeeded else { return }
        Task { @MainActor in
            ErrorLog.shared.record(AppError(area: .general, title: String(localized: "Een sleutel kon niet worden bewaard in de sleutelhanger.")))
        }
    }

    /// After the Keychain dialog closes, macOS activates the app that was in front before.
    /// Without a Dock icon our window then stays behind it: bring it back.
    private static func bringWindowBack() {
        DispatchQueue.main.async {
            guard let window = NSApp.windows.first(where: { $0.isVisible && $0.canBecomeMain }) else { return }
            NSApp.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil)
        }
    }
}

/// What came of a request to the Keychain.
private struct KeychainAnswer {
    var succeeded: Bool
    var data: Data?
}

private enum KeychainHelper {
    /// The app is not signed with the helper's certificate, such as a build of your own.
    private static let refusedCaller: Int32 = 3

    /// Nil when there is no helper to use: the debug binary, or an app signed by someone else.
    static func run(_ action: String, _ account: String, input: Data = Data()) -> KeychainAnswer? {
        let program = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/TeamsRecorderKeychain")
        guard FileManager.default.isExecutableFile(atPath: program.path) else { return nil }
        let process = Process(), stdin = Pipe(), stdout = Pipe()
        process.executableURL = program
        process.arguments = [action, account]
        process.standardInput = stdin
        process.standardOutput = stdout
        guard (try? process.run()) != nil else { return nil }
        // A helper that refuses can be gone before the write: that must be an error, not a signal that ends the app.
        _ = fcntl(stdin.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        // The secret goes through a pipe: arguments are visible to every program.
        try? stdin.fileHandleForWriting.write(contentsOf: input)
        try? stdin.fileHandleForWriting.close()
        let output = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        if process.terminationStatus == refusedCaller { return nil }
        return KeychainAnswer(succeeded: process.terminationStatus == 0, data: process.terminationStatus == 0 ? output : nil)
    }
}

/// The Keychain without the helper.
private enum DirectKeychain {
    private static func query(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "nl.sourcelabs.teamsrecorder", kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> KeychainAnswer {
        var request = query(account)
        request[kSecReturnData as String] = true
        var item: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &item)
        return KeychainAnswer(succeeded: status == errSecSuccess, data: item as? Data)
    }

    static func write(_ value: String, for account: String) -> KeychainAnswer {
        guard !value.isEmpty else {
            let status = SecItemDelete(query(account) as CFDictionary)
            return KeychainAnswer(succeeded: status == errSecSuccess || status == errSecItemNotFound)
        }
        let updated = SecItemUpdate(query(account) as CFDictionary, [kSecValueData as String: Data(value.utf8)] as CFDictionary)
        guard updated == errSecItemNotFound else { return KeychainAnswer(succeeded: updated == errSecSuccess) }
        var item = query(account)
        item[kSecValueData as String] = Data(value.utf8)
        return KeychainAnswer(succeeded: SecItemAdd(item as CFDictionary, nil) == errSecSuccess)
    }
}
