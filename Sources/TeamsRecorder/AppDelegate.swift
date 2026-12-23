import AppKit
import SwiftUI
import TeamsRecorderCore

/// Shows the window with the recordings when you open the app yourself, for example from Spotlight.
/// A menu bar app has no Dock icon, so without this, opening it again would show nothing.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        ThemeRow.apply()
        if DockPreference.stored() { NSApp.setActivationPolicy(.regular) }
        guard !launchedInBackground else { return }
        // Wait for the scenes, so the window can be opened.
        DispatchQueue.main.async { RecordingsWindow.show() }
    }

    /// Closes a running recording.
    @MainActor static var beforeQuit: (() -> Void)?

    func applicationWillTerminate(_ notification: Notification) {
        Self.beforeQuit?()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        RecordingsWindow.show()
        return false
    }

    /// At login and after an update the app starts quietly in the menu bar.
    private var launchedInBackground: Bool {
        if CommandLine.arguments.contains(AppRelaunch.backgroundArgument) { return true }
        let event = NSAppleEventManager.shared().currentAppleEvent
        return event?.eventID == kAEOpenApplication
            && event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    }
}

/// Opens the recordings window from places without a SwiftUI environment, such as the app delegate.
@MainActor
enum RecordingsWindow {
    /// Set by a view in the menu bar, where SwiftUI's `openWindow` is available.
    static var open: (() -> Void)?

    /// Right after launch the menu bar icon may not exist yet, so this tries again for up to two seconds.
    static func show(attempt: Int = 0) {
        guard let open else {
            if attempt < 20 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { show(attempt: attempt + 1) }
            }
            return
        }
        WindowFront.bring(identifierContaining: "recordings") { open() }
    }
}

/// Hands SwiftUI's `openWindow` to `RecordingsWindow`. Attached to the menu bar icon, which always exists.
struct RecordingsWindowOpener: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            RecordingsWindow.open = { openWindow(id: "recordings") }
        }
    }
}
