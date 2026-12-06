import AppKit
import SwiftUI

/// Status of Accessibility access, used to read the title of ad-hoc calls from the Teams window.
/// macOS forgets this access after each update of the app, so the app does not ask at start.
struct AccessibilityRow: View {
    @StateObject private var state = AccessibilityState()

    var body: some View {
        // Follows the real status: switching on asks for access, and the switch turns on once it is granted.
        Toggle(isOn: Binding(
            get: { state.isTrusted },
            set: { $0 ? TeamsWindowReader.resetAndRequestAccess() : TeamsWindowReader.removeAccess() }
        )) {
            Text("Titel van ad-hoc calls uit Teams lezen")
            Text(state.isTrusted
                 ? String(localized: "Gebruikt Toegankelijkheid")
                 : String(localized: "Vraagt Toegankelijkheid. Zet Teams Recorder daarna aan in Systeeminstellingen."))
        }
        .onAppear { state.startWatching() }
        .onDisappear { state.stopWatching() }
    }
}

@MainActor
private final class AccessibilityState: ObservableObject {
    @Published private(set) var isTrusted = AXIsProcessTrusted()
    private var timer: Timer?

    /// The status changes in System Settings, outside the app: check it every second while Settings is open.
    func startWatching() {
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.isTrusted = AXIsProcessTrusted() }
        }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }
}
