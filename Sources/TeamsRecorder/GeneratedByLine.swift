import AppKit
import SwiftUI
import TeamsRecorderCore

/// "Gemaakt op deze Mac met (large-v3-turbo) · 6 dec 2026, 7:13", followed by a link that shows the file in Finder.
/// With `tracks`, a second line tells the language and model per track.
struct GeneratedByLine: View {
    let engine: String
    let createdAt: Date
    let file: URL
    var tracks: [TrackTranscription]? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            mainLine
            if let tracks, !tracks.isEmpty {
                Text(TrackTranscription.line(tracks)).foregroundStyle(.secondary).font(.caption)
            }
        }
    }

    private var mainLine: some View {
        let label = EngineLabel(engine)
        return HStack(spacing: 6) {
            Text("Gemaakt \(label.place) met").foregroundStyle(.secondary)
            Text(label.model)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(.secondary.opacity(0.15), in: Capsule())
            Text("· \(createdAt.formatted(date: .abbreviated, time: .shortened)) ·").foregroundStyle(.secondary)
            Button("Toon in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            .buttonStyle(.link)
        }
        .font(.caption)
    }
}
