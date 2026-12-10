import Foundation
import Testing
@testable import TeamsRecorderCore

struct SummaryTests {
    let transcript = Transcript(
        segments: [TranscriptSegment(speaker: .others, start: 0, end: 2, text: "Zullen we de release vrijdag doen?")],
        engine: "Lokaal: small", language: "nl", createdAt: Date()
    )

    @Test func buildsMessagesWithMeetingDetailsAndTranscript() {
        let metadata = RecordingMetadata(
            startedAt: Date(timeIntervalSince1970: 1_700_000_000),
            title: "Release-overleg",
            organizer: Participant(name: "Piet"),
            invitees: [Participant(name: "Kees")]
        )
        let messages = SummaryPrompt.messages(instructions: "Vat samen.", metadata: metadata, transcript: transcript.compactLines().joined(separator: "\n"))

        #expect(messages.map(\.role) == ["system", "user"])
        #expect(messages[0].content == "Vat samen.")
        #expect(messages[1].content.contains("Onderwerp: Release-overleg"))
        #expect(messages[1].content.contains("Genodigden: Piet, Kees"))
        #expect(messages[1].content.contains("Soort: geplande meeting"))
        #expect(messages[1].content.hasSuffix("[00:00] Anderen: Zullen we de release vrijdag doen?"))
    }

    @Test func leavesOutInviteesForAdHocCall() {
        let metadata = RecordingMetadata(startedAt: Date(), isAdHoc: true)
        let user = SummaryPrompt.messages(instructions: "", metadata: metadata, transcript: transcript.compactLines().joined(separator: "\n"))[1].content
        #expect(user.contains("Soort: ad-hoc call"))
        #expect(!user.contains("Genodigden"))
    }

    @Test func parsesChatCompletionContent() throws {
        let json = ###"{"id":"x","choices":[{"index":0,"message":{"role":"assistant","content":"## Samenvatting\nKort."}}]}"###
        #expect(try ChatCompletionParser.content(from: Data(json.utf8)) == "## Samenvatting\nKort.")
    }

    @Test func stripsThinkingFromReasoningModels() throws {
        let json = ###"{"choices":[{"message":{"content":"<think>hmm</think>\n\n## Samenvatting\nKort."}}]}"###
        #expect(try ChatCompletionParser.content(from: Data(json.utf8)) == "## Samenvatting\nKort.")
    }

    @Test func rejectsEmptyAnswer() {
        let json = #"{"choices":[{"message":{"content":null}}]}"#
        #expect(throws: ChatCompletionParser.Failure.self) { try ChatCompletionParser.content(from: Data(json.utf8)) }
    }

    @Test func decodesSettingsWithMissingFieldsAsDefaults() throws {
        let settings = try JSONDecoder().decode(SummarySettings.self, from: Data(#"{"instructions":"Kort."}"#.utf8))
        #expect(settings.instructions == "Kort.")
        #expect(settings.providerModels.isEmpty)
        #expect(settings.defaultChoice == SummarySettings().defaultChoice)
    }
}

struct SummaryInstructionsTests {
    @Test func defaultFollowsTheLanguage() {
        #expect(SummaryPrompt.defaultInstructions(for: "nl").hasPrefix("Je vat een opgenomen"))
        #expect(SummaryPrompt.defaultInstructions(for: "en").hasPrefix("You summarize a recorded"))
    }

    @Test func uneditedDefaultsFollowTheCurrentLanguage() {
        for stored in [SummaryPrompt.dutchInstructions, SummaryPrompt.englishInstructions] {
            #expect(SummaryPrompt.resolved(stored, for: "en") == SummaryPrompt.englishInstructions)
            #expect(SummaryPrompt.resolved(stored, for: "nl") == SummaryPrompt.dutchInstructions)
        }
    }

    @Test func editedInstructionsStay() {
        let edited = SummaryPrompt.dutchInstructions + "\n- Houd het kort."
        #expect(SummaryPrompt.resolved(edited, for: "en") == edited)
        #expect(SummaryPrompt.resolved("", for: "en") == "")
    }
}

struct SummaryDetailTests {
    @Test func previousDefaultFollowsTheNewDefault() {
        #expect(SummaryPrompt.resolved(SummaryPrompt.previousDutchInstructions, for: "nl") == SummaryPrompt.dutchInstructions)
        #expect(SummaryPrompt.resolved(SummaryPrompt.previousEnglishInstructions, for: "nl") == SummaryPrompt.dutchInstructions)
        #expect(SummaryPrompt.resolved("Vat kort samen.", for: "nl") == "Vat kort samen.")
        #expect(SummaryPrompt.dutchInstructions.contains("## Besproken onderwerpen"))
        #expect(SummaryPrompt.englishInstructions.contains("## Topics discussed"))
    }

    @Test func detailsMentionTheDuration() {
        let metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0), endedAt: Date(timeIntervalSince1970: 140 * 60))
        #expect(SummaryPrompt.details(metadata).contains("Duur: 140 minuten"))
    }
}

struct SummaryStorageTests {
    @Test func keepsTheLanguageOfTheSummary() throws {
        let summary = Summary(markdown: "# Notes", engine: "Lokaal: gemma", createdAt: Date(timeIntervalSince1970: 0), language: "en")
        let decoded = try JSONDecoder().decode(Summary.self, from: JSONEncoder().encode(summary))
        #expect(decoded.language == "en")
    }

    @Test func readsSummariesWithoutALanguage() throws {
        let json = Data(##"{"markdown":"# Notes","engine":"Lokaal: gemma","createdAt":0}"##.utf8)
        #expect(try JSONDecoder().decode(Summary.self, from: json).language == nil)
    }
}
