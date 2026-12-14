import AppKit
import TeamsRecorderCore

/// The answer to "Controleer op updates" from the menu and to "Nu controleren" in Settings.
@MainActor
enum UpdateDialog {
    static func checkAndAsk(_ updater: Updater) async {
        await updater.check()
        NSApp.activate()
        let alert = NSAlert()
        // Above every window, also the Settings window it may be opened from.
        alert.layout()
        alert.window.level = .floating
        if let update = updater.available {
            alert.messageText = String(localized: "Versie \(update.version.description) is beschikbaar")
            alert.informativeText = String(localized: "Je hebt versie \(updater.currentVersion). De app herstart na het installeren. Loopt er een opname, dan wacht de update tot die klaar is.")
            if !update.notes.isEmpty { alert.accessoryView = notesView(Changelog.text(update.notes)) }
            alert.addButton(withTitle: String(localized: "Installeren"))
            alert.addButton(withTitle: String(localized: "Later"))
            if alert.runModal() == .alertFirstButtonReturn {
                await updater.install()
            }
        } else if case let .failed(error) = updater.status {
            alert.alertStyle = .warning
            alert.messageText = String(localized: "Controle op updates mislukt")
            alert.informativeText = [error.title, error.fix].compactMap { $0 }.joined(separator: "\n")
            alert.runModal()
        } else {
            alert.messageText = String(localized: "Geen update")
            alert.informativeText = String(localized: "Je hebt de nieuwste versie (\(updater.currentVersion)).")
            alert.runModal()
        }
    }

    /// The release notes, scrollable, under the question.
    private static func notesView(_ text: String) -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 420, height: 220))
        scroll.hasVerticalScroller = true
        scroll.borderType = .bezelBorder
        let textView = NSTextView(frame: scroll.contentView.bounds)
        textView.string = text
        textView.isEditable = false
        textView.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.autoresizingMask = [.width]
        scroll.documentView = textView
        return scroll
    }
}
