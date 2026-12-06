import Foundation
import TeamsRecorderCore

/// Downloads whisper.cpp models and llama.cpp chat models into Application Support and tells which ones are present.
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
        download(id: model.id, from: model.downloadURL, to: file(for: model))
    }

    func file(for model: LocalChatModel) -> URL {
        Self.directory.appendingPathComponent(model.fileName)
    }

    func isDownloaded(_ model: LocalChatModel) -> Bool {
        FileManager.default.fileExists(atPath: file(for: model).path)
    }

    func download(_ model: LocalChatModel) {
        download(id: model.id, from: model.downloadURL, to: file(for: model))
    }

    var isParakeetDownloaded: Bool { ParakeetEngine.isDownloaded }

    func downloadParakeet() {
        let id = LocalTranscriptionAdvisor.parakeetID
        guard !downloading.contains(id) else { return }
        downloading.insert(id)
        lastError = nil
        Task {
            do {
                try await ParakeetEngine.download()
            } catch {
                lastError = String(localized: "Download van Parakeet mislukt: \(error.localizedDescription)")
            }
            downloading.remove(id)
        }
    }

    private func download(id: String, from url: URL, to destination: URL) {
        guard !downloading.contains(id) else { return }
        downloading.insert(id)
        lastError = nil
        Task {
            do {
                let (temporary, response) = try await URLSession.shared.download(from: url)
                guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                    throw URLError(.badServerResponse)
                }
                try FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
                try? FileManager.default.removeItem(at: destination)
                try FileManager.default.moveItem(at: temporary, to: destination)
            } catch {
                lastError = String(localized: "Download van \(id) mislukt: \(error.localizedDescription)")
            }
            downloading.remove(id)
        }
    }
}
