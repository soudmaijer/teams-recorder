import AppKit

/// The standard macOS About window, with the maker and where to report problems.
enum AboutPanel {
    static let issuesURL = URL(string: "https://github.com/soudmaijer/teams-recorder/issues")!

    @MainActor
    static func show() {
        let credits = NSMutableAttributedString(
            string: String(localized: "Gemaakt door Stephan Oudmaijer") + "\n\n",
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .foregroundColor: NSColor.labelColor]
        )
        credits.append(NSAttributedString(
            string: String(localized: "Problemen en ideeën melden op GitHub"),
            attributes: [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .link: issuesURL]
        ))
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        credits.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: credits.length))
        // A menu bar app is not active by itself; without this the window opens behind other apps.
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
    }
}
