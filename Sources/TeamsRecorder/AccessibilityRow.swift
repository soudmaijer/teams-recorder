import AppKit
import SwiftUI

/// Status of Accessibility access, used to read the title of ad-hoc calls from the Teams window.
/// macOS forgets this access after each update of the app, so the app does not ask at start.
struct AccessibilityRow: View {
    @StateObject private var state = AccessibilityState()

    var body: some View {
        HStack {
            VStack(alignment: .leading) {
                Text("Titel van ad-hoc calls uit Teams lezen")
                Text(state.isTrusted
                     ? "Toegankelijkheid staat aan"
                     : "Staat Teams Recorder al aan in Systeeminstellingen? Dan hoort die schakelaar bij een oudere versie. Klik op de knop en zet hem opnieuw aan.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if state.isTrusted {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Button("Toestemming geven") {
                    TeamsWindowReader.resetAndRequestAccess()
                }
            }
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
