import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerNamesTests {
    let start = Date(timeIntervalSince1970: 0)

    @Test func namesReplaceTheLabels() {
        let names = SpeakerNames(me: "Stephan", others: "Jarno")
        #expect(names.label(for: .me) == "Stephan")
        #expect(names.label(for: .others) == "Jarno")
        #expect(SpeakerNames(me: " ", others: nil).label(for: .me) == "Ik")
        #expect(SpeakerNames().label(for: .others) == "Anderen")
    }

    @Test func theOnlyOtherInviteeNamesTheOthers() {
        let metadata = RecordingMetadata(startedAt: start, organizer: Participant(name: "Stephan"), invitees: [Participant(name: "Jarno")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "stephan").others == "Jarno")
    }

    @Test func severalOtherInviteesKeepAnderen() {
        let metadata = RecordingMetadata(startedAt: start, invitees: [Participant(name: "Jarno"), Participant(name: "Kees")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan").others == nil)
    }

    @Test func adHocCallWithoutInviteesUsesTheTitle() {
        let metadata = RecordingMetadata(startedAt: start, title: "Jarno Walgemoed", isAdHoc: true)
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan").others == "Jarno Walgemoed")
    }

    @Test func aNameSetByHandWins() {
        var metadata = RecordingMetadata(startedAt: start, invitees: [Participant(name: "Jarno")])
        metadata.othersName = "Jarno W."
        #expect(SpeakerNames.forMeeting(metadata, myName: nil).others == "Jarno W.")
    }

    @Test func othersNameIsStoredAndOldMetadataStillLoads() throws {
        var metadata = RecordingMetadata(startedAt: start)
        metadata.othersName = "Jarno"
        let decoded = try JSONDecoder().decode(RecordingMetadata.self, from: JSONEncoder().encode(metadata))
        #expect(decoded.othersName == "Jarno")
        let old = try JSONDecoder().decode(RecordingMetadata.self, from: Data(#"{"startedAt":0,"invitees":[]}"#.utf8))
        #expect(old.othersName == nil)
    }

    @Test func transcriptAndPromptUseTheNames() {
        let transcript = Transcript(segments: [
            TranscriptSegment(speaker: .others, start: 0, end: 1, text: "Hoi."),
            TranscriptSegment(speaker: .me, start: 2, end: 3, text: "Hallo."),
        ], engine: "", language: "nl", createdAt: start)
        let names = SpeakerNames(me: "Stephan", others: "Jarno")

        #expect(transcript.markdown(names: names) == "[00:00] **Jarno:** Hoi.\n\n[00:02] **Stephan:** Hallo.")
        #expect(transcript.compactLines(names: names) == ["[00:00] Jarno: Hoi.", "[00:02] Stephan: Hallo."])
        let user = SummaryPrompt.messages(instructions: "", metadata: RecordingMetadata(startedAt: start), transcript: "", names: names)[1].content
        #expect(user.contains("Opgenomen door (\"Ik\"): Stephan"))
        #expect(user.contains("Andere spreker (\"Anderen\"): Jarno"))
    }
}

struct SpeakingTimeTests {
    @Test func listsSpeakersInOrderWithTheirTime() {
        let transcript = Transcript(segments: [
            TranscriptSegment(speaker: .me, start: 0, end: 5, text: "Hoi."),
            TranscriptSegment(speaker: .others, start: 5, end: 65, text: "Lang verhaal.", otherSpeaker: 2),
            TranscriptSegment(speaker: .others, start: 65, end: 75, text: "Ik ook.", otherSpeaker: 1),
            TranscriptSegment(speaker: .me, start: 75, end: 80, text: "Goed."),
        ], engine: "", language: "nl", createdAt: Date())

        #expect(transcript.speakingTime(names: SpeakerNames(me: "Stephan", numbered: [2: "Jarno"])) == [
            SpeakerTime(name: "Stephan", seconds: 10),
            SpeakerTime(name: "Jarno", seconds: 60),
            SpeakerTime(name: "Spreker 1", seconds: 10),
        ])
    }
}

struct KnownPeopleTests {
    @Test func listsYouAndTheOtherPerson() {
        #expect(SpeakerNames(me: "Sanne de Boer", others: "Mark Jansen").knownPeople == ["Sanne de Boer", "Mark Jansen"])
    }

    @Test func leavesOutUnknownAndEmptyNames() {
        #expect(SpeakerNames(me: "Sanne de Boer", others: nil).knownPeople == ["Sanne de Boer"])
        #expect(SpeakerNames(me: " ", others: nil).knownPeople == [])
    }
}
