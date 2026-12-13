import Foundation
import Testing
@testable import TeamsRecorderCore

struct MeetingLinkTests {
    private let base = Date(timeIntervalSince1970: 1_800_000_000)

    private func meeting(_ title: String, _ startMinutes: Double, _ endMinutes: Double, teams: Bool = true) -> CalendarMeeting {
        CalendarMeeting(title: title, start: base.addingTimeInterval(startMinutes * 60), end: base.addingTimeInterval(endMinutes * 60),
                        organizer: Participant(name: "Mark Jansen"), invitees: [Participant(name: "Sanne de Boer")],
                        isTeamsMeeting: teams, joinURL: nil)
    }

    private func recording(from start: Double, to end: Double, callTitle: String? = "Microsoft Teams-vergadering") -> RecordingMetadata {
        var metadata = RecordingMetadata(startedAt: base.addingTimeInterval(start * 60), endedAt: base.addingTimeInterval(end * 60), isAdHoc: true)
        metadata.callTitle = callTitle
        return metadata
    }

    @Test func candidatesOverlapTheRecordingOnceEachInOrder() {
        let intake = meeting("Intake oefenen", 0, 60)
        let presentation = meeting("Presentatie modules", 90, 150)
        let later = meeting("Borrel", 300, 360)
        let candidates = MeetingLink.candidates([presentation, intake, later, intake], for: recording(from: 4, to: 168))
        #expect(candidates.map(\.title) == ["Intake oefenen", "Presentatie modules"])
    }

    @Test func suggestsTheRunningMeetingDespiteTheDefaultTeamsName() {
        let metadata = recording(from: 4, to: 168)
        let candidates = [meeting("Intake oefenen", 0, 60), meeting("Presentatie modules", 90, 150)]
        #expect(MeetingLink.suggested(candidates, for: metadata)?.title == "Intake oefenen")
    }

    @Test func linkingTakesPeopleAndTitle() {
        var metadata = recording(from: 4, to: 168)
        metadata.title = "Microsoft Teams-vergadering"
        metadata.link(to: meeting("Intake oefenen", 0, 60))
        #expect(metadata.title == "Intake oefenen")
        #expect(metadata.organizer?.name == "Mark Jansen")
        #expect(metadata.invitees.map(\.name) == ["Sanne de Boer"])
        #expect(!metadata.isAdHoc)
    }

    @Test func linkingKeepsATitleYouTyped() {
        var metadata = recording(from: 4, to: 168)
        metadata.title = "Training Sanne"
        metadata.link(to: meeting("Intake oefenen", 0, 60))
        #expect(metadata.title == "Training Sanne")
    }
}

struct TextReplacementTests {
    @Test func replacesWholeWordsIgnoringCase() {
        let result = TextReplacement.replace("Ayn", with: "Ain-Joonas", in: "Ayn gaf feedback. ayn en Ayne.", wholeWords: true)
        #expect(result.text == "Ain-Joonas gaf feedback. Ain-Joonas en Ayne.")
        #expect(result.count == 2)
    }

    @Test func replacesInsideWordsWhenAsked() {
        #expect(TextReplacement.replace("Ayn", with: "X", in: "Ayne", wholeWords: false).text == "Xe")
    }

    @Test func treatsSpecialCharactersLiterally() {
        let result = TextReplacement.replace("a.b", with: "$1 \\", in: "a.b axb", wholeWords: true)
        #expect(result.text == "$1 \\ axb")
        #expect(result.count == 1)
    }

    @Test func emptySearchChangesNothing() {
        #expect(TextReplacement.replace(" ", with: "x", in: "tekst", wholeWords: true).count == 0)
    }

    @Test func wordBoundaryWorksNextToAccents() {
        #expect(TextReplacement.count("Ain", in: "Aïn Ain-Joonas Ainé", wholeWords: true) == 1)
    }
}
