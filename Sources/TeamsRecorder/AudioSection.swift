import SwiftUI
import TeamsRecorderCore

/// Whether the audio of a recording still exists, and how much space it takes.
@MainActor
final class AudioFiles: ObservableObject {
    @Published private(set) var exists: Bool
    @Published private(set) var size: Int64
    @Published private(set) var lastError: AppError?
    @Published var isConfirmingDelete = false
    private let recording: Recording
    private let store: RecordingStore

    init(recording: Recording, store: RecordingStore) {
        self.recording = recording
        self.store = store
        exists = store.hasAudio(recording)
        size = store.audioSize(of: recording)
    }

    func delete() {
        do {
            try store.deleteAudio(of: recording)
            lastError = nil
        } catch {
            lastError = ErrorLog.shared.record(error, area: .recording, fallbackTitle: String(localized: "Audio verwijderen mislukt"))
        }
        exists = store.hasAudio(recording)
        size = store.audioSize(of: recording)
    }
}

/// The player, and once there is a transcript, a button to delete the audio and free the space.
struct AudioSection: View {
    let recording: Recording
    let hasTranscript: Bool
    @ObservedObject var audio: AudioFiles

    var body: some View {
        DetailSection(title: "Opname") {
            if audio.exists {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Afspelen kan met de balk onderaan het venster, ook bij het transcript en de samenvatting.")
                        .foregroundStyle(.secondary)
                    if hasTranscript {
                        Button("Audio verwijderen (\(ByteCountFormatter.string(fromByteCount: audio.size, countStyle: .file)))", role: .destructive) {
                            audio.isConfirmingDelete = true
                        }
                    }
                }
            } else {
                Text("Audio verwijderd").foregroundStyle(.secondary)
            }
            if let error = audio.lastError {
                ErrorView(error: error)
            }
        }
        .confirmationDialog("Audio van deze meeting verwijderen?", isPresented: $audio.isConfirmingDelete) {
            Button("Audio verwijderen", role: .destructive) { audio.delete() }
        } message: {
            Text("Het transcript en de samenvatting blijven bewaard. De audio gaat naar de Prullenmand. Opnieuw transcriberen kan daarna niet meer.")
        }
    }
}
