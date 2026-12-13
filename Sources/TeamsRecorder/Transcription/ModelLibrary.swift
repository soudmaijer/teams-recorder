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

    /// The file llama-server opens; other parts of a split model sit next to it.
    func file(for model: LocalChatModel) -> URL {
        Self.directory.appendingPathComponent(model.localPath)
    }

    func isDownloaded(_ model: LocalChatModel) -> Bool {
        model.localPaths.allSatisfy { FileManager.default.fileExists(atPath: Self.directory.appendingPathComponent($0).path) }
    }

    func download(_ model: LocalChatModel) {
        let files = zip(model.downloadURLs, model.localPaths.map { Self.directory.appendingPathComponent($0) })
        download(id: model.id, files: Array(files))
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
        download(id: id, files: [(url, destination)])
    }

    /// Downloads the files one after the other; a file that is already there is skipped.
    private func download(id: String, files: [(URL, URL)]) {
        guard !downloading.contains(id) else { return }
        downloading.insert(id)
        lastError = nil
        Task {
            do {
                for (url, destination) in files where !FileManager.default.fileExists(atPath: destination.path) {
                    let (temporary, response) = try await URLSession.shared.download(from: url)
                    guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                        throw URLError(.badServerResponse)
                    }
                    try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try FileManager.default.moveItem(at: temporary, to: destination)
                }
            } catch {
                lastError = String(localized: "Download van \(id) mislukt: \(error.localizedDescription)")
            }
            downloading.remove(id)
        }
    }
}
