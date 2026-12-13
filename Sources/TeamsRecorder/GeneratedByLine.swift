import AppKit
import SwiftUI
import TeamsRecorderCore

/// One line under a transcript or summary: the model and detected languages as pills, when, and a Finder link.
/// Where it ran ("op deze Mac", "via OpenRouter") is in the model pill's tooltip.
struct GeneratedByLine: View {
    let engine: String
    let createdAt: Date
    let file: URL
    var tracks: [TrackTranscription]? = nil
    /// Language codes to show when there are no tracks, such as the language a summary was written in.
    var languages: [String]? = nil
    /// The copy button sits at the end of this line, above the text box, so it never covers text or the scroll bar.
    var copyText: (() -> String)? = nil
    /// "Opnieuw": transcribe or summarize again. Sits next to Kopiëren in the same style.
    var redo: (() -> Void)? = nil
    var canRedo = true
    /// "Sprekers": names the speakers of a transcript.
    var speakers: (() -> Void)? = nil
    /// "Vervangen": find and replace in a summary.
    var replace: (() -> Void)? = nil
    /// The progress of a new run, top right next to the buttons.
    var progress: AnyView? = nil

    var body: some View {
        let label = EngineLabel(engine)
        HStack(spacing: 6) {
            Pill(text: label.model).help(String(localized: "Gemaakt \(label.place)"))
            ForEach(languageNames, id: \.self) { Pill(text: $0) }
            Text("· \(createdAt.formatted(date: .abbreviated, time: .shortened)) ·").foregroundStyle(.secondary)
            Button("Toon in Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            }
            .buttonStyle(.link)
            if progress != nil || speakers != nil || replace != nil || redo != nil || copyText != nil { Spacer() }
            if let progress { progress }
            if let speakers {
                Button(action: speakers) { Label("Sprekers", systemImage: "person.2") }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let replace {
                Button(action: replace) { Label("Vervangen", systemImage: "text.magnifyingglass") }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let redo {
                Button(action: redo) { Label("Opnieuw", systemImage: "arrow.clockwise") }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(!canRedo)
            }
            if let copyText { CopyButton(text: copyText) }
        }
        .font(.caption)
    }

    private var languageNames: [String] {
        if let languages { return languages.map { Locale.current.localizedString(forLanguageCode: $0) ?? $0 } }
        return TrackTranscription.languages(tracks ?? [])
    }
}

private struct Pill: View {
    let text: String

    var body: some View {
        Text(text)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.secondary.opacity(0.15), in: Capsule())
    }
}
