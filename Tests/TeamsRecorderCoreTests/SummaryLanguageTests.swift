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
        // A Dutch summary still gets English instructions; only the output language is Dutch.
        let fromOldDutchDefault = SummaryLanguage.instructions(SummaryPrompt.dutchInstructions, language: "nl")
        #expect(fromOldDutchDefault.hasPrefix("You summarize a recorded"))
        #expect(fromOldDutchDefault.contains("## Topics discussed"))
        #expect(fromOldDutchDefault.contains("headings included, in Dutch."))
        #expect(fromOldDutchDefault.contains("Translate the headings given above into Dutch"))
        #expect(!fromOldDutchDefault.contains("exactly these headings"))
    }

    @Test func editedInstructionsStayAndGetTheLanguage() {
        let edited = SummaryLanguage.instructions("Vat kort samen.", language: "en")
        #expect(edited == "Vat kort samen.\n\n" + SummaryLanguage.sentence(for: "en") + "\n\n" + SummaryLanguage.onlyWhatWasSaid)
    }

    @Test func everyPromptForbidsInventing() {
        #expect(SummaryLanguage.instructions(SummaryPrompt.dutchInstructions, language: "nl").hasSuffix(SummaryLanguage.onlyWhatWasSaid))
        #expect(SummaryLanguage.instructions("Eigen.", language: "en").hasSuffix(SummaryLanguage.onlyWhatWasSaid))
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
