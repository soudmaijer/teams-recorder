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

    /// The names of the other people in the call (excluding the user), read from the Teams video tiles.
    /// Returns an empty array when Teams is not running or has no Accessibility access.
    static func participantNames() -> [String] {
        let labels = tileLabels()
        return TeamsParticipants.otherNames(fromTileLabels: labels)
    }

    /// The user's mute state in Teams: read from the mute button, with the own video tile as fallback.
    /// Also returns the button, so `muteState(of:)` can read it again without searching.
    static func findMuteState() -> (state: TeamsMuteState, button: AXUIElement?) {
        let button = microphoneButton()
        return (TeamsMuteState.resolve(buttonLabel: button.map(label), tileLabels: tileLabels), button)
    }

    /// The mute state from a button found before; nil when the button is gone or its text is not known.
    static func muteState(of button: AXUIElement) -> TeamsMuteState? {
        guard let muted = TeamsMuteLabels.muteState(fromButtonLabel: label(of: button)) else { return nil }
        return muted ? .muted : .unmuted
    }

    private static func label(of button: AXUIElement) -> String {
        var description: CFTypeRef?
        AXUIElementCopyAttributeValue(button, kAXDescriptionAttribute as CFString, &description)
        return description as? String ?? ""
    }

    /// The mute button, found by its language independent DOM identifier.
    private static func microphoneButton() -> AXUIElement? {
        guard AXIsProcessTrusted(),
              let teams = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        else { return nil }
        var budget = 20_000
        return findMicrophoneButton(in: AXUIElementCreateApplication(teams.processIdentifier), budget: &budget, depth: 0)
    }

    /// Walks the accessibility tree and stops at the first element with identifier "microphone-button".
    private static func findMicrophoneButton(in element: AXUIElement, budget: inout Int, depth: Int) -> AXUIElement? {
        guard budget > 0, depth < 60 else { return nil }
        budget -= 1

        var identifier: CFTypeRef?
        AXUIElementCopyAttributeValue(element, "AXDOMIdentifier" as CFString, &identifier)
        if identifier as? String == "microphone-button" { return element }

        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
              let list = children as? [AXUIElement]
        else { return nil }
        for child in list {
            if let button = findMicrophoneButton(in: child, budget: &budget, depth: depth + 1) { return button }
        }
        return nil
    }

    /// The accessibility descriptions of the Teams video tiles.
    private static func tileLabels() -> [String] {
        guard AXIsProcessTrusted(),
              let teams = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first
        else { return [] }

        let application = AXUIElementCreateApplication(teams.processIdentifier)
        var labels: [String] = []
        collectTileLabels(from: application, into: &labels, budget: 20_000, depth: 0)
        return labels
    }

    /// Walks the accessibility tree and gathers the descriptions of the video tiles (AXImage).
    private static func collectTileLabels(from element: AXUIElement, into labels: inout [String], budget: inout Int, depth: Int) {
        guard budget > 0, depth < 60 else { return }
        budget -= 1

        var role: CFTypeRef?
        AXUIElementCopyAttributeValue(element, kAXRoleAttribute as CFString, &role)
        if role as? String == kAXImageRole as String {
            var description: CFTypeRef?
            AXUIElementCopyAttributeValue(element, kAXDescriptionAttribute as CFString, &description)
            if let text = description as? String, !text.isEmpty { labels.append(text) }
        }

        var children: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXChildrenAttribute as CFString, &children) == .success,
              let list = children as? [AXUIElement]
        else { return }
        for child in list {
            collectTileLabels(from: child, into: &labels, budget: &budget, depth: depth + 1)
        }
    }

    private static func collectTileLabels(from element: AXUIElement, into labels: inout [String], budget: Int, depth: Int) {
        var remaining = budget
        collectTileLabels(from: element, into: &labels, budget: &remaining, depth: depth)
    }
}
