import OSLog
import UserNotifications

/// Shows macOS notifications for recordings and updates. macOS asks once for permission.
enum Notifier {
    private static let logger = Logger(subsystem: "nl.sourcelabs.teamsrecorder", category: "notifications")

    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { granted, error in
            if let error {
                logger.error("Notification permission failed: \(error.localizedDescription, privacy: .public)")
            } else if !granted {
                logger.notice("Notifications are not allowed")
            }
        }
    }

    static func show(_ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
