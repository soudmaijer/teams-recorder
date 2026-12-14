import Foundation
import Testing
@testable import TeamsRecorderCore

struct RecordingListTests {
    let base = Date(timeIntervalSince1970: 1_800_000_000)

    func recording(_ id: String, minutesAgo: Double, title: String? = nil) -> Recording {
        Recording(
            folder: URL(fileURLWithPath: "/tmp/\(id)"),
            metadata: RecordingMetadata(startedAt: base - minutesAgo * 60, title: title)
        )
    }

    func ids(_ recordings: [Recording]) -> [String] { recordings.map(\.id) }

    @Test func insertsNewestFirst() {
        let list = [recording("b", minutesAgo: 10), recording("c", minutesAgo: 20)]
        let result = RecordingList.upserting(recording("a", minutesAgo: 1), into: list)
        #expect(ids(result) == ["a", "b", "c"])
    }

    @Test func insertsInTheMiddleAndAtTheEnd() {
        let list = [recording("a", minutesAgo: 1), recording("c", minutesAgo: 30)]
        let middle = RecordingList.upserting(recording("b", minutesAgo: 10), into: list)
        #expect(ids(middle) == ["a", "b", "c"])
        let end = RecordingList.upserting(recording("d", minutesAgo: 60), into: middle)
        #expect(ids(end) == ["a", "b", "c", "d"])
    }

    @Test func insertsIntoEmptyList() {
        #expect(ids(RecordingList.upserting(recording("a", minutesAgo: 1), into: [])) == ["a"])
    }

    @Test func replacesTheRecordingWithTheSameId() {
        let list = [recording("a", minutesAgo: 1), recording("b", minutesAgo: 10)]
        let result = RecordingList.upserting(recording("b", minutesAgo: 10, title: "Nieuw"), into: list)
        #expect(ids(result) == ["a", "b"])
        #expect(result[1].metadata.title == "Nieuw")
    }

    @Test func removesTheRecordingWithTheSameId() {
        let list = [recording("a", minutesAgo: 1), recording("b", minutesAgo: 10)]
        #expect(ids(RecordingList.removing(recording("a", minutesAgo: 1), from: list)) == ["b"])
        #expect(ids(RecordingList.removing(recording("z", minutesAgo: 5), from: list)) == ["a", "b"])
    }
}
