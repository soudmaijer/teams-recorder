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
        case .none:
            break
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

/// The "Toestemmingen" section in Settings → Algemeen.
struct PermissionsSection: View {
    @StateObject private var state = PermissionsState()

    var body: some View {
        Section("Toestemmingen") {
            PermissionRow(
                title: String(localized: "Toegankelijkheid"),
                explanation: String(localized: "Leest de titel en deelnemers van ad-hoc calls uit het Teams-venster. Na een update moet je dit soms opnieuw aanzetten."),
                status: state.accessibility,
                action: PermissionAction.forAccessibility(state.accessibility),
                perform: { state.perform($0, for: .accessibility) }
            )
            PermissionRow(
                title: String(localized: "Meldingen"),
                explanation: String(localized: "Meldt het begin en einde van een opname en nieuwe updates."),
                status: state.notifications,
                action: PermissionAction.forNotifications(state.notifications),
                perform: { state.perform($0, for: .notifications) }
            )
        }
        .onAppear { state.startWatching() }
        .onDisappear { state.stopWatching() }
    }
}

private struct PermissionRow: View {
    let title: String
    let explanation: String
    let status: PermissionStatus
    let action: PermissionAction
    let perform: (PermissionAction) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Image(systemName: status == .granted ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(status == .granted ? .green : .orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(explanation).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let label = Self.label(action) {
                Button(label) { perform(action) }
            } else {
                Text("Aan").foregroundStyle(.secondary)
            }
        }
    }

    private static func label(_ action: PermissionAction) -> String? {
        switch action {
        case .none: nil
        case .request: String(localized: "Aanzetten")
        case .repair: String(localized: "Herstellen")
        case .openSettings: String(localized: "Open Systeeminstellingen")
        }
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
