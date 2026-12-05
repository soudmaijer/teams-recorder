import AppKit

/// A menu bar app is not active when its menu is used, so a window it opens can stay behind other apps.
/// This activates the app, opens the window and puts it in front.
@MainActor
enum WindowFront {
    static func bring(identifierContaining identifier: String, open: () -> Void) {
        NSApp.activate(ignoringOtherApps: true)
        open()
        DispatchQueue.main.async {
            let window = NSApp.windows.first { $0.identifier?.rawValue.contains(identifier) == true && $0.isVisible }
            window?.makeKeyAndOrderFront(nil)
            window?.orderFrontRegardless()
        }
    }
}
