import AppKit

/// The answer to "Controleer op updates" from the menu: a dialog, because the menu is closed by then.
@MainActor
enum UpdateDialog {
    static func checkAndAsk(_ updater: Updater) async {
        await updater.check()
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        if let update = updater.available {
            alert.messageText = String(localized: "Versie \(update.version.description) is beschikbaar")
            alert.informativeText = String(localized: "Je hebt versie \(updater.currentVersion). De app herstart na het installeren. Loopt er een opname, dan wacht de update tot die klaar is.")
            alert.addButton(withTitle: String(localized: "Installeren"))
            alert.addButton(withTitle: String(localized: "Later"))
            if alert.runModal() == .alertFirstButtonReturn {
                await updater.install()
            }
        } else if case let .failed(message) = updater.status {
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Controle op updates mislukt")
            alert.informativeText = message
            alert.runModal()
        } else {
            alert.messageText = String(localized: "Geen update")
            alert.informativeText = String(localized: "Je hebt de nieuwste versie (\(updater.currentVersion)).")
            alert.runModal()
        }
    }
}
