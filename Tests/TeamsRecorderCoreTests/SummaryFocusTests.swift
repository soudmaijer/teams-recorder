import Foundation
import Testing
@testable import TeamsRecorderCore

struct SummaryFocusTests {
    @Test func addsTheFocusToTheInstructions() {
        let result = SummaryFocus.instructions("Base", focus: "  feedback per student ")
        #expect(result.hasPrefix("Base\n\n"))
        #expect(result.contains("focus on: feedback per student"))
    }

    @Test func leavesInstructionsAloneWithoutFocus() {
        #expect(SummaryFocus.instructions("Base", focus: nil) == "Base")
        #expect(SummaryFocus.instructions("Base", focus: "  \n") == "Base")
    }

    @Test func readsPeopleFromNotes() {
        let notes = """
            ### People
            - Sanne de Boer: student, presented module 2
            * Mark Jansen: trainer

            ### Module 2 (10:00)
            - Something that is not a person
            """
        #expect(PartContext.people(inNotes: notes) == ["Sanne de Boer: student, presented module 2", "Mark Jansen: trainer"])
    }

    @Test func notesWithoutPeopleHeadingGiveNoPeople() {
        #expect(PartContext.people(inNotes: "### Topic\n- Sanne: student").isEmpty)
    }

    @Test func laterPartReplacesThePersonOfTheSameName() {
        let context = PartContext(focus: "feedback", people: ["Sanne de Boer: student"])
            .adding(notes: "### People\n- **Sanne de Boer**: student, got feedback on her slides\n- Mark Jansen: trainer")
        #expect(context.people == ["**Sanne de Boer**: student, got feedback on her slides", "Mark Jansen: trainer"])
        #expect(context.focus == "feedback")
    }

    @Test func partPromptCarriesFocusAndEarlierPeople() {
        let metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0))
        let messages = SummaryPrompt.partMessages(metadata: metadata, part: "Ik: hallo", number: 2, of: 3, language: "nl",
                                                  context: PartContext(focus: "feedback per student", people: ["Sanne de Boer: student"]))
        #expect(messages[0].content.contains("focus on: feedback per student"))
        #expect(messages[0].content.contains(PartContext.peopleHeading))
        #expect(messages[1].content.contains("- Sanne de Boer: student"))
    }

    @Test func firstPartHasNoEarlierPeople() {
        let metadata = RecordingMetadata(startedAt: Date(timeIntervalSince1970: 0))
        let messages = SummaryPrompt.partMessages(metadata: metadata, part: "Ik: hallo", number: 1, of: 3, language: "nl")
        #expect(!messages[1].content.contains("earlier parts"))
    }

    @Test func summaryKeepsItsFocus() throws {
        let summary = Summary(markdown: "x", engine: "e", createdAt: Date(timeIntervalSince1970: 0), language: "nl", focus: "feedback")
        let decoded = try JSONDecoder().decode(Summary.self, from: JSONEncoder().encode(summary))
        #expect(decoded.focus == "feedback")
        let old = try JSONDecoder().decode(Summary.self, from: Data(#"{"markdown":"x","engine":"e","createdAt":0}"#.utf8))
        #expect(old.focus == nil)
    }
}
