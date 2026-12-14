import Foundation
import TeamsRecorderCore

/// Downloads whisper.cpp models and llama.cpp chat models into Application Support and tells which ones are present.
@MainActor
final class ModelLibrary: ObservableObject {
    @Published private(set) var downloading: Set<String> = []
    @Published private(set) var lastError: AppError?
    /// Bumped after a removal, so views check again what is on disk.
    @Published private(set) var revision = 0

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

    // MARK: Removing

    func remove(_ model: LocalWhisperModel) {
        remove([file(for: model)], name: "Whisper \(model.id)")
    }

    /// All files of the model; a model in several files also loses its folder.
    func remove(_ model: LocalChatModel) {
        var urls = model.localPaths.map { Self.directory.appendingPathComponent($0) }
        if model.localPaths.count > 1 { urls = [Self.directory.appendingPathComponent(model.id, isDirectory: true)] }
        remove(urls, name: model.name)
    }

    func removeParakeet() {
        guard let folder = ParakeetEngine.modelFolder else {
            lastError = ErrorLog.shared.record(AppError(area: .transcription, title: String(localized: "De map van Parakeet is niet gevonden")))
            return
        }
        remove([folder], name: "Parakeet v3")
    }

    /// Files and folders in the models folder that belong to no model, with their size.
    var strayEntries: [(name: String, bytes: Int64)] {
        _ = revision
        let names = (try? FileManager.default.contentsOfDirectory(atPath: Self.directory.path)) ?? []
        return ModelCleanup.strayEntries(in: names).map { ($0, Self.bytes(at: Self.directory.appendingPathComponent($0))) }
    }

    func removeStray(_ name: String) {
        // Only a name that is really stray, so no model can be removed this way.
        guard ModelCleanup.strayEntries(in: [name]) == [name], !name.contains("/") else { return }
        remove([Self.directory.appendingPathComponent(name)], name: name)
    }

    /// The size on disk of a downloaded model.
    func bytes(of model: LocalChatModel) -> Int64 {
        model.localPaths.reduce(0) { $0 + Self.bytes(at: Self.directory.appendingPathComponent($1)) }
    }

    func bytes(of model: LocalWhisperModel) -> Int64 { Self.bytes(at: file(for: model)) }

    var parakeetBytes: Int64 { ParakeetEngine.modelFolder.map(Self.bytes) ?? 0 }

    private func remove(_ urls: [URL], name: String) {
        do {
            for url in urls where FileManager.default.fileExists(atPath: url.path) {
                try FileManager.default.removeItem(at: url)
            }
            lastError = nil
        } catch {
            lastError = ErrorLog.shared.record(error, area: .transcription, fallbackTitle: String(localized: "Verwijderen van \(name) mislukt"), context: name)
        }
        revision += 1
    }

    /// A file's size, or the total of a folder.
    static func bytes(at url: URL) -> Int64 {
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return 0 }
        guard isFolder.boolValue else {
            return (try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize).flatMap { $0 }.map(Int64.init) ?? 0
        }
        let files = FileManager.default.enumerator(at: url, includingPropertiesForKeys: [.totalFileAllocatedSizeKey])
        var total: Int64 = 0
        while let file = files?.nextObject() as? URL {
            total += Int64((try? file.resourceValues(forKeys: [.totalFileAllocatedSizeKey]).totalFileAllocatedSize ?? 0) ?? 0)
        }
        return total
    }

    func downloadParakeet() {
        let id = LocalTranscriptionAdvisor.parakeetID
        guard !downloading.contains(id) else { return }
        downloading.insert(id)
        lastError = nil
        Task {
            do {
                try await ParakeetEngine.download()
            } catch {
                lastError = ErrorLog.shared.record(error, area: .transcription, fallbackTitle: String(localized: "Download van Parakeet mislukt"), context: "Parakeet")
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
                lastError = ErrorLog.shared.record(error, area: .transcription, fallbackTitle: String(localized: "Download van \(id) mislukt"), context: id)
            }
            downloading.remove(id)
        }
    }
}
