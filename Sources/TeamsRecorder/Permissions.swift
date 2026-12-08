import AppKit
import SwiftUI
import TeamsRecorderCore
import UserNotifications

/// Follows the Accessibility and notification permissions. They change in System Settings, outside the app,
/// so the status is checked every second while a view that shows it is open.
@MainActor
final class PermissionsState: ObservableObject {
    @Published private(set) var accessibility: PermissionStatus = AXIsProcessTrusted() ? .granted : .denied
    @Published private(set) var notifications: PermissionStatus = .granted
    private var timer: Timer?

    func startWatching() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        accessibility = AXIsProcessTrusted() ? .granted : .denied
        Task {
            let settings = await UNUserNotificationCenter.current().notificationSettings()
            notifications = Self.status(settings.authorizationStatus)
        }
    }

    func perform(_ action: PermissionAction, for permission: SystemSettingsPane) {
        switch action {
        case .remove:
            TeamsWindowReader.removeAccess()
            refresh()
        case .request:
            Task {
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                refresh()
            }
        case .repair:
            TeamsWindowReader.resetAndRequestAccess()
            permission.open()
        case .openSettings:
            permission.open()
        }
    }

    private static func status(_ authorization: UNAuthorizationStatus) -> PermissionStatus {
        switch authorization {
        case .notDetermined: .notAsked
        case .denied: .denied
        default: .granted
        }
    }
}

/// The System Settings pages of the permissions.
enum SystemSettingsPane {
    case accessibility
    case notifications

    func open() {
        let bundleID = Bundle.main.bundleIdentifier ?? "nl.sourcelabs.teamsrecorder"
        let address = switch self {
        case .accessibility: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case .notifications: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(bundleID)"
        }
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }
}

/// The "Toestemmingen" section in Settings → Algemeen. Each switch follows the real status:
/// flipping it asks macOS or opens System Settings, and the switch moves once the status changes.
struct PermissionsSection: View {
    @StateObject private var state = PermissionsState()

    var body: some View {
        Section("Toestemmingen") {
            Toggle(isOn: Binding(
                get: { state.accessibility == .granted },
                set: { state.perform(PermissionAction.forAccessibility(turningOn: $0), for: .accessibility) }
            )) {
                Text("Toegankelijkheid")
                Text("Leest de titel en deelnemers van ad-hoc calls uit het Teams-venster. Na een update moet je dit soms opnieuw aanzetten.")
            }
            Toggle(isOn: Binding(
                get: { state.notifications == .granted },
                set: { state.perform(PermissionAction.forNotifications(turningOn: $0, status: state.notifications), for: .notifications) }
            )) {
                Text("Meldingen")
                Text("Meldt het begin en einde van een opname en nieuwe updates.")
            }
        }
        .onAppear { state.startWatching() }
        .onDisappear { state.stopWatching() }
    }
}

/// Shown while an ad-hoc call is recorded without Accessibility: the meeting title cannot be read.
struct AccessibilityWarning: View {
    @StateObject private var state = PermissionsState()

    var body: some View {
        Group {
            if state.accessibility != .granted {
                HStack(spacing: 12) {
                    Label("Meeting-titel en deelnemers kunnen niet uit Teams gelezen worden: Toegankelijkheid staat uit.",
                          systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Button("Herstellen") { state.perform(.repair, for: .accessibility) }
                }
            }
        }
        .onAppear { state.startWatching() }
        .onDisappear { state.stopWatching() }
    }
}
