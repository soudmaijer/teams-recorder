import Foundation
import TeamsRecorderCore

/// Downloads whisper.cpp models into Application Support and tells which ones are present.
@MainActor
final class ModelLibrary: ObservableObject {
    @Published private(set) var downloading: Set<String> = []
    @Published private(set) var lastError: String?

    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TeamsRecorder/Models", isDirectory: true)
    }

    func file(for model: LocalWhisperModel) -> URL {
        Self.directory.appendingPathComponent(model.fileName)
    }

    func isDownloaded(_ model: LocalWhisperModel) -> Bool {
        FileManager.default.fileExists(atPath: file(for: model).path)
    }

    func download(_ model: LocalWhisperModel) {
        guard !downloading.contains(model.id) else { return }
        downloading.insert(model.id)
        lastError = nil
        Task {
            do {
                let (temporary, response) = try await URLSession.shared.download(from: model.downloadURL)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }
                try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
                let destination = file(for: model)
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: temporary, to: destination)
            } catch {
                lastError = "Download van \(model.id) mislukt: \(error.localizedDescription)"
            }
            downloading.remove(model.id)
        }
    }
}
