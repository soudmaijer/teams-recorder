import Foundation
import Testing
@testable import TeamsRecorderCore

struct RecordingCacheTests {
    @Test func loadsOnceUntilRemoved() {
        let cache = RecordingCache<String>()
        var loads = 0
        func load() -> String? { loads += 1; return "transcript \(loads)" }

        #expect(cache.value(for: "a", load: load) == "transcript 1")
        #expect(cache.value(for: "a", load: load) == "transcript 1")
        #expect(loads == 1)

        cache.remove("a")
        #expect(cache.value(for: "a", load: load) == "transcript 2")
    }

    @Test func looksAgainForAMissingValue() {
        let cache = RecordingCache<String>()
        var loads = 0

        #expect(cache.value(for: "a") { loads += 1; return nil } == nil)
        #expect(cache.value(for: "a") { loads += 1; return "found" } == "found")
        #expect(loads == 2)
    }

    @Test func keepsRecordingsApart() {
        let cache = RecordingCache<Int>()

        #expect(cache.value(for: "a") { 1 } == 1)
        #expect(cache.value(for: "b") { 2 } == 2)
    }
}
