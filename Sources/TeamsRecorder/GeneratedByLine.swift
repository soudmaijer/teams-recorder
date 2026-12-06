import AppKit
import SwiftUI

/// "Gemaakt met Lokaal: large-v3-turbo op 6 dec 2026, 7:13", with a link that shows the file in Finder.
struct GeneratedByLine: View {
    let engine: String
    let createdAt: Date
    let file: URL

    var body: some View {
        HStack {
            Text("Gemaakt met \(engine) op \(createdAt.formatted(date: .abbreviated, time: .shortened))")
                .foregroundStyle(.secondary)
            Spacer()
            Button("Toon in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            .buttonStyle(.link)
        }
        .font(.caption)
    }
}
