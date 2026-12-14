import Foundation
import Testing
@testable import TeamsRecorderCore

struct RecordingStoreTests {
    let store = RecordingStore(
        root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    )

    @Test func createsFolderWithMetadata() throws {
        let startedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let recording = try store.createRecording(startedAt: startedAt)

        #expect(FileManager.default.fileExists(atPath: recording.folder.path))
        #expect(store.list().map(\.id) == [recording.id])
        #expect(store.list().first?.metadata == recording.metadata)
    }

    @Test func findsOneRecordingByItsID() throws {
        let first = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        _ = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_100))

        #expect(store.recording(withID: first.id)?.metadata == first.metadata)
        #expect(store.recording(withID: "missing") == nil)
    }

    @Test func createsUniqueFolderForSameSecond() throws {
        let startedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let first = try store.createRecording(startedAt: startedAt)
        let second = try store.createRecording(startedAt: startedAt)

        #expect(first.folder != second.folder)
        #expect(second.id.hasSuffix("-2"))
    }

    @Test func deleteRemovesRecording() throws {
        let kept = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let deleted = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_100))

        try store.delete(deleted)

        #expect(!FileManager.default.fileExists(atPath: deleted.folder.path))
        #expect(store.list().map(\.id) == [kept.id])
    }

    @Test func deleteAudioKeepsTranscriptAndMetadata() throws {
        let recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        for file in recording.audioFiles { try Data(repeating: 1, count: 100).write(to: file) }
        try Data("{}".utf8).write(to: recording.transcriptFile)
        #expect(store.audioSize(of: recording) == 200)

        try store.deleteAudio(of: recording)

        #expect(!store.hasAudio(recording))
        #expect(store.audioSize(of: recording) == 0)
        #expect(FileManager.default.fileExists(atPath: recording.transcriptFile.path))
        #expect(store.list().map(\.id) == [recording.id])
    }

    @Test func savesEndTime() throws {
        var recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        recording.metadata.endedAt = recording.metadata.startedAt + 90
        try store.save(recording)

        #expect(store.list().first?.metadata.duration == 90)
    }

    @Test func savesAdHocFlag() throws {
        var recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        recording.metadata.isAdHoc = true
        try store.save(recording)

        #expect(store.list().first?.metadata.isAdHoc == true)
    }

    @Test func savesAndLoadsTranscript() throws {
        let recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let transcript = Transcript(
            segments: [TranscriptSegment(speaker: .me, start: 0, end: 1, text: "Hallo.")],
            engine: "Lokaal: small", language: "nl", createdAt: Date(timeIntervalSince1970: 1_700_000_100)
        )
        #expect(store.loadTranscript(for: recording) == nil)

        try store.saveTranscript(transcript, for: recording)

        #expect(store.loadTranscript(for: recording) == transcript)
        #expect(try String(contentsOf: recording.transcriptMarkdownFile, encoding: .utf8) == transcript.markdown)
    }

    @Test func savesAndLoadsSummary() throws {
        let recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let summary = Summary(markdown: "## Samenvatting\nKort.", engine: "Remote: x", createdAt: Date(timeIntervalSince1970: 1_700_000_100))

        try store.saveSummary(summary, for: recording)

        #expect(store.loadSummary(for: recording) == summary)
        #expect(try String(contentsOf: recording.summaryMarkdownFile, encoding: .utf8) == summary.markdown)
    }

    @Test func listsNewestFirstAndSkipsUnknownFolders() throws {
        let older = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let newer = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_500))
        try FileManager.default.createDirectory(
            at: store.root.appendingPathComponent("not-a-recording"), withIntermediateDirectories: true
        )

        #expect(store.list().map(\.id) == [newer.id, older.id])
    }
}
