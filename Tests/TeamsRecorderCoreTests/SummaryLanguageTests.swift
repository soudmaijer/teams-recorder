import Foundation
import Testing
@testable import TeamsRecorderCore

struct SummaryLanguageTests {
    @Test func defaultsToTheDetectedLanguage() {
        let english = [TrackTranscription(speaker: .others, language: "en", model: "m"), TrackTranscription(speaker: .me, language: "en", model: "m")]
        #expect(SummaryLanguage.detected(in: english, fallback: "nl") == "en")
    }

    @Test func aTieGoesToTheOthers() {
        let mixed = [TrackTranscription(speaker: .others, language: "en", model: "m"), TrackTranscription(speaker: .me, language: "nl", model: "m")]
        #expect(SummaryLanguage.detected(in: mixed, fallback: "nl") == "en")
    }

    @Test func fallsBackWhenNothingWasDetected() {
        #expect(SummaryLanguage.detected(in: [TrackTranscription(speaker: .me, language: "auto", model: "m")], fallback: "nl") == "nl")
        #expect(SummaryLanguage.detected(in: nil, fallback: "en") == "en")
        #expect(SummaryLanguage.detected(in: [TrackTranscription(speaker: .me, language: "ja", model: "m")], fallback: "nl") == "nl")
    }

    @Test func defaultInstructionsFollowTheLanguage() {
        let english = SummaryLanguage.instructions(SummaryPrompt.dutchInstructions, language: "en")
        #expect(english.contains("## Summary"))
        #expect(english.contains("in English."))
        #expect(!english.contains("language of the transcript"))
        let german = SummaryLanguage.instructions(SummaryPrompt.dutchInstructions, language: "de")
        #expect(german.contains("in German."))
        let dutch = SummaryLanguage.instructions(SummaryPrompt.englishInstructions, language: "nl")
        #expect(dutch.contains("in Dutch.") && !dutch.contains("taal van het transcript"))
    }

    @Test func editedInstructionsStayAndGetTheLanguage() {
        let edited = SummaryLanguage.instructions("Vat kort samen.", language: "en")
        #expect(edited == "Vat kort samen.\n\nWrite the whole summary, headings included, in English.")
    }

    @Test func choicesResolveToALanguage() {
        let english = [TrackTranscription(speaker: .others, language: "en", model: "m")]
        #expect(SummaryLanguage.Choice.automatic.resolve(tracks: english, appLanguage: "nl") == "en")
        #expect(SummaryLanguage.Choice.automatic.resolve(tracks: nil, appLanguage: "nl") == "nl")
        #expect(SummaryLanguage.Choice.system.resolve(tracks: english, appLanguage: "nl") == "nl")
        #expect(SummaryLanguage.Choice.dutch.resolve(tracks: english, appLanguage: "en") == "nl")
        #expect(SummaryLanguage.Choice.english.resolve(tracks: nil, appLanguage: "nl") == "en")
    }
}
