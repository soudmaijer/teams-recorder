import Foundation
import Testing
@testable import TeamsRecorderCore

struct SummaryReviewTests {
    private let original = Array(repeating: "woord", count: 100).joined(separator: " ")

    @Test func acceptsAReviewOfAboutTheSameLength() {
        let reviewed = Array(repeating: "woord", count: 90).joined(separator: " ")
        #expect(SummaryReview.accepted(original: original, reviewed: reviewed) == reviewed)
    }

    @Test func keepsTheOriginalWhenTheReviewLostTooMuch() {
        let reviewed = Array(repeating: "woord", count: 79).joined(separator: " ")
        #expect(SummaryReview.accepted(original: original, reviewed: reviewed) == original)
    }

    @Test func keepsTheOriginalWhenTheReviewIsEmpty() {
        #expect(SummaryReview.accepted(original: original, reviewed: "  ") == original)
    }

    @Test func promptHasPeopleFocusAndLanguageButNoNewContent() {
        let messages = SummaryReview.messages(summary: "## Samenvatting\nKort.",
                                              context: PartContext(focus: "feedback per student", people: ["Sanne de Boer: student"]),
                                              language: "nl")
        #expect(messages[0].content.contains("focus on: feedback per student"))
        #expect(messages[0].content.contains("using only what the summary already says"))
        #expect(!messages[0].content.contains("Give that the most room"))
        #expect(messages[0].content.contains("Dutch"))
        #expect(messages[1].content.contains("- Sanne de Boer: student"))
        #expect(messages[1].content.hasSuffix("## Samenvatting\nKort."))
    }

    @Test func reviewingHasItsOwnProgressText() {
        #expect(SummaryProgress(phase: .reviewing).text(at: Date()).contains("controleren"))
    }
}
