import AppKit
import SwiftUI
import TeamsRecorderCore

/// "Gemaakt op deze Mac met (large-v3-turbo) · 6 dec 2026, 7:13", with a link below that shows the file in Finder.
struct GeneratedByLine: View {
    let engine: String
    let createdAt: Date
    let file: URL

    var body: some View {
        let label = EngineLabel(engine)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text("Gemaakt \(label.place) met").foregroundStyle(.secondary)
                Text(label.model)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(.secondary.opacity(0.15), in: Capsule())
                Text("· \(createdAt.formatted(date: .abbreviated, time: .shortened))").foregroundStyle(.secondary)
            }
            Button("Toon in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            .buttonStyle(.link)
        }
        .font(.caption)
    }
}
