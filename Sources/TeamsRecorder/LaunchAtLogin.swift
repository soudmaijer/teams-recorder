import Foundation
import ServiceManagement
import TeamsRecorderCore

/// Starts the app when you log in, via the login items of macOS.
@MainActor
final class LaunchAtLogin: ObservableObject {
    @Published private(set) var isEnabled = SMAppService.mainApp.status == .enabled
    @Published private(set) var lastError: AppError?

    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            lastError = nil
        } catch {
            lastError = ErrorLog.shared.record(error, area: .general, fallbackTitle: String(localized: "Wijzigen van Start bij inloggen mislukt"))
        }
        isEnabled = SMAppService.mainApp.status == .enabled
    }
}
