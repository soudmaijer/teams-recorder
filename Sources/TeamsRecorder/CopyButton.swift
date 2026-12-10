import AppKit
import SwiftUI

/// Shows "Gekopieerd" for two seconds after a copy.
@MainActor
final class CopyFeedback: ObservableObject {
    @Published private(set) var copied = false

    func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            copied = false
        }
    }
}

/// Copies the text of a transcript or summary to the clipboard.
struct CopyButton: View {
    let text: () -> String
    @StateObject private var feedback = CopyFeedback()

    var body: some View {
        Button {
            feedback.copy(text())
        } label: {
            Label(feedback.copied ? "Gekopieerd" : "Kopiëren", systemImage: feedback.copied ? "checkmark" : "doc.on.doc")
        }
        // Bordered: it floats over scrolling text, which must not show through.
        .buttonStyle(.bordered)
        .controlSize(.small)
        .help("Kopieer naar het klembord")
    }
}
