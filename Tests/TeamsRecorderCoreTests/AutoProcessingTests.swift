import Foundation
import Testing
@testable import TeamsRecorderCore

struct AutoProcessingTests {
    private func defaults() -> UserDefaults {
        let name = "AutoProcessingTests-\(UUID().uuidString)"
        return UserDefaults(suiteName: name)!
    }

    @Test func offByDefault() {
        let processing = AutoProcessing(defaults: defaults())
        #expect(!processing.transcribes)
        #expect(!processing.summarizes)
    }

    @Test func summarizesOnlyWithAutomaticTranscription() {
        let store = defaults()
        store.set(true, forKey: AutoProcessing.summarizeKey)
        #expect(!AutoProcessing(defaults: store).summarizes)
        store.set(true, forKey: AutoProcessing.transcribeKey)
        #expect(AutoProcessing(defaults: store).transcribes)
        #expect(AutoProcessing(defaults: store).summarizes)
    }
}
