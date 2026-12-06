import AppKit
import ApplicationServices
import TeamsRecorderCore

/// Reads the titles of the Teams windows via the Accessibility API.
enum TeamsWindowReader {
    static let bundleID = "com.microsoft.teams2"

    /// Shows the system prompt for Accessibility access when the app does not have it yet.
    @discardableResult
    static func requestAccess() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// macOS keeps the Accessibility entry of an older build switched on, but it does not count for this build.
    /// Removes that entry, so the system prompt adds the current build and you only switch it on.
    static func resetAndRequestAccess() {
        removeAccess()
        requestAccess()
    }

    /// Removes the Accessibility entry of this app from System Settings.
    static func removeAccess() {
        let reset = Process()
        reset.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        reset.arguments = ["reset", "Accessibility", Bundle.main.bundleIdentifier ?? "nl.sourcelabs.teamsrecorder"]
        try? reset.run()
        reset.waitUntilExit()
    }

    static func windowTitles() -> [String] {
        guard AXIsProcessTrusted(),
              let teams = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        else { return [] }

        let application = AXUIElementCreateApplication(teams.processIdentifier)
        var windows: CFTypeRef?
        guard AXUIElementCopyAttributeValue(application, kAXWindowsAttribute as CFString, &windows) == .success,
              let windowList = windows as? [AXUIElement]
        else { return [] }

        return windowList.compactMap { window in
            var title: CFTypeRef?
            AXUIElementCopyAttributeValue(window, kAXTitleAttribute as CFString, &title)
            return title as? String
        }
    }

    static func meetingTitle() -> String? {
        TeamsWindowTitle.meetingTitle(from: windowTitles())
    }
}
