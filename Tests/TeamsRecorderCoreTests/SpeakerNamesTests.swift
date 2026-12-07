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
