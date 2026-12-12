import AppKit
import Foundation
import Security
import TeamsRecorderCore

/// Stores secrets (API keys) in the login Keychain.
enum KeychainStore {
    static let service = "nl.sourcelabs.teamsrecorder"

    static func read(_ account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
        ]
        var item: CFTypeRef?
        let started = Date()
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if SystemDialog.probablyShown(callDuration: Date().timeIntervalSince(started)) { bringWindowBack() }
        guard status == errSecSuccess, let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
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

    static func write(_ value: String, for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(item as CFDictionary, nil)
    }
}
