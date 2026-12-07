import Foundation
import Testing
@testable import TeamsRecorderCore

struct AudioFileNameTests {
    let store = RecordingStore(
        root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    )

    @Test func newRecordingWritesCrashSafeAAC() throws {
        let recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))

        #expect(recording.teamsAudioFile.lastPathComponent == "teams.aac")
        #expect(recording.microphoneAudioFile.lastPathComponent == "microphone.aac")
    }

    @Test func olderRecordingKeepsItsM4A() throws {
        let recording = try store.createRecording(startedAt: Date(timeIntervalSince1970: 1_700_000_000))
        for name in ["teams.m4a", "microphone.m4a"] {
            try Data([1]).write(to: recording.folder.appendingPathComponent(name))
        }

        #expect(recording.teamsAudioFile.lastPathComponent == "teams.m4a")
        #expect(recording.microphoneAudioFile.lastPathComponent == "microphone.m4a")
    }
}
