import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerSeparationTests {
    @Test func settingsFromBeforeTheThresholdUseTheDefault() throws {
        let old = Data(#"{"detectsSpeakers": true}"#.utf8)
        let settings = try JSONDecoder().decode(TranscriptionSettings.self, from: old)
        #expect(settings.speakerMergeThreshold == SpeakerSeparation.defaultThreshold)
    }

    @Test func keepsAChosenThreshold() throws {
        var settings = TranscriptionSettings()
        settings.speakerMergeThreshold = 0.8
        let decoded = try JSONDecoder().decode(TranscriptionSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.speakerMergeThreshold == 0.8)
    }

    @Test func aThresholdOutsideTheRangeIsClamped() throws {
        let stored = Data(#"{"speakerMergeThreshold": 5}"#.utf8)
        #expect(try JSONDecoder().decode(TranscriptionSettings.self, from: stored).speakerMergeThreshold == 1.0)
        #expect(SpeakerSeparation.clamped(0.1) == 0.3)
    }
}
