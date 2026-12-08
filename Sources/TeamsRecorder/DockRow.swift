import AppKit
import SwiftUI
import TeamsRecorderCore

/// Shows the app in the Dock and in Cmd-Tab, next to the menu bar icon. Applies at once.
struct DockRow: View {
    @AppStorage(DockPreference.key) private var showsInDock = false

    var body: some View {
        Toggle("Toon in Dock", isOn: $showsInDock)
            .onChange(of: showsInDock) { DockRow.apply(showsInDock) }
    }

    @MainActor
    static func apply(_ showsInDock: Bool = DockPreference.stored()) {
        NSApp.setActivationPolicy(showsInDock ? .regular : .accessory)
        // Changing the policy deactivates the app: keep the Settings window in front.
        NSApp.activate()
    }
}
