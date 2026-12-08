import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerNamesTests {
    let start = Date(timeIntervalSince1970: 0)

    @Test func namesReplaceTheLabels() {
        let names = SpeakerNames(me: "Stephan", others: "Jarno")
        #expect(names.sideLabel(for: .me) == "Stephan")
        #expect(names.sideLabel(for: .others) == "Jarno")
        #expect(SpeakerNames(me: " ", others: nil).sideLabel(for: .me) == "Ik")
        #expect(SpeakerNames().sideLabel(for: .others) == "Anderen")
    }

    /// The transcript rows label each segment: recognized participants show as "Spreker N", not as the side.
    @Test func segmentLabelShowsTheRecognizedSpeaker() {
        let names = SpeakerNames(me: "Stephan", others: nil, numbered: [3: "Kees"])
        #expect(names.label(for: TranscriptSegment(speaker: .me, start: 0, end: 1, text: "a")) == "Stephan")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 1, end: 2, text: "b", otherSpeaker: 2)) == "Spreker 2")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 2, end: 3, text: "c", otherSpeaker: 3)) == "Kees")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 3, end: 4, text: "d")) == "Anderen")
    }

    @Test func renamingAnAdHocCallDoesNotRenameTheOthers() throws {
        var metadata = RecordingMetadata(startedAt: start, title: "Jarno Walgemoed", isAdHoc: true)
        metadata.callTitle = "Jarno Walgemoed"
        metadata.title = "AO Standup 08-12-2026"
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan").others == "Jarno Walgemoed")
        let renamedWithoutCallTitle = RecordingMetadata(startedAt: start, title: "AO Standup", isAdHoc: true)
        #expect(SpeakerNames.forMeeting(renamedWithoutCallTitle, myName: "Stephan").others == nil)
    }

    @Test func oldAdHocMetadataTakesItsTitleAsCallTitle() throws {
        let json = #"{"startedAt":"2026-12-07T20:08:54Z","title":"Jarno Walgemoed","isAdHoc":true,"invitees":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let metadata = try decoder.decode(RecordingMetadata.self, from: Data(json.utf8))
        #expect(metadata.callTitle == "Jarno Walgemoed")
    }

    @Test func severalRecognizedSpeakersGetNoSuggestedName() {
        var metadata = RecordingMetadata(startedAt: start, title: "AO Standup 08-12-2026", isAdHoc: true)
        metadata.callTitle = "AO Standup 08-12-2026"
        let transcript = Transcript(segments: [
            TranscriptSegment(speaker: .others, start: 0, end: 1, text: "a", otherSpeaker: 1),
            TranscriptSegment(speaker: .others, start: 1, end: 2, text: "b", otherSpeaker: 2),
            TranscriptSegment(speaker: .others, start: 2, end: 3, text: "c"),
        ], engine: "test", language: "nl", createdAt: start)
        let names = SpeakerNames.forMeeting(metadata, myName: "Stephan", transcript: transcript)
        #expect(names.others == nil)
        #expect(names.label(for: transcript.segments[2]) == "Anderen")
        metadata.othersName = "Team"
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan", transcript: transcript).others == "Team")
    }

    @Test func theOnlyOtherInviteeNamesTheOthers() {
        let metadata = RecordingMetadata(startedAt: start, organizer: Participant(name: "Stephan"), invitees: [Participant(name: "Jarno")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "stephan").others == "Jarno")
    }

    @Test func severalOtherInviteesKeepAnderen() {
        let metadata = RecordingMetadata(startedAt: start, invitees: [Participant(name: "Jarno"), Participant(name: "Kees")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "Stephan").others == nil)
    }

    @Test func adHocCallWithoutInviteesUsesTheCallTitle() {
        var metadata = RecordingMetadata(startedAt: start, title: "Jarno Walgemoed", isAdHoc: true)
        metadata.callTitle = "Jarno Walgemoed"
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
