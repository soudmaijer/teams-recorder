import Foundation
import Testing
@testable import TeamsRecorderCore

struct SpeakerNamesTests {
    let start = Date(timeIntervalSince1970: 0)

    @Test func namesReplaceTheLabels() {
        let names = SpeakerNames(me: "Sanne", others: "Mark")
        #expect(names.sideLabel(for: .me) == "Sanne")
        #expect(names.sideLabel(for: .others) == "Mark")
        #expect(SpeakerNames(me: " ", others: nil).sideLabel(for: .me) == "Ik")
        #expect(SpeakerNames().sideLabel(for: .others) == "Anderen")
    }

    /// The transcript rows label each segment: recognized participants show as "Spreker N", not as the side.
    @Test func segmentLabelShowsTheRecognizedSpeaker() {
        let names = SpeakerNames(me: "Sanne", others: nil, numbered: [3: "Kees"])
        #expect(names.label(for: TranscriptSegment(speaker: .me, start: 0, end: 1, text: "a")) == "Sanne")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 1, end: 2, text: "b", otherSpeaker: 2)) == "Spreker 2")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 2, end: 3, text: "c", otherSpeaker: 3)) == "Kees")
        #expect(names.label(for: TranscriptSegment(speaker: .others, start: 3, end: 4, text: "d")) == "Anderen")
    }

    @Test func renamingAnAdHocCallDoesNotRenameTheOthers() throws {
        var metadata = RecordingMetadata(startedAt: start, title: "Mark Walgemoed", invitees: [Participant(name: "Mark Walgemoed")], isAdHoc: true)
        metadata.title = "AO Standup 08-12-2026"
        #expect(SpeakerNames.forMeeting(metadata, myName: "Sanne").others == "Mark Walgemoed")
    }

    @Test func oldAdHocMetadataTakesItsTitleAsCallTitle() throws {
        let json = #"{"startedAt":"2026-12-07T20:08:54Z","title":"Mark Walgemoed","isAdHoc":true,"invitees":[]}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let metadata = try decoder.decode(RecordingMetadata.self, from: Data(json.utf8))
        #expect(metadata.callTitle == "Mark Walgemoed")
    }

    @Test func severalRecognizedSpeakersGetNoSuggestedName() {
        var metadata = RecordingMetadata(startedAt: start, title: "AO Standup 08-12-2026", isAdHoc: true)
        metadata.callTitle = "AO Standup 08-12-2026"
        let transcript = Transcript(segments: [
            TranscriptSegment(speaker: .others, start: 0, end: 1, text: "a", otherSpeaker: 1),
            TranscriptSegment(speaker: .others, start: 1, end: 2, text: "b", otherSpeaker: 2),
            TranscriptSegment(speaker: .others, start: 2, end: 3, text: "c"),
        ], engine: "test", language: "nl", createdAt: start)
        let names = SpeakerNames.forMeeting(metadata, myName: "Sanne", transcript: transcript)
        #expect(names.others == nil)
        #expect(names.label(for: transcript.segments[2]) == "Onbekend")
        metadata.othersName = "Team"
        #expect(SpeakerNames.forMeeting(metadata, myName: "Sanne", transcript: transcript).others == "Team")
    }

    @Test func theOnlyOtherInviteeNamesTheOthers() {
        let metadata = RecordingMetadata(startedAt: start, organizer: Participant(name: "Sanne"), invitees: [Participant(name: "Mark")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "sanne").others == "Mark")
    }

    @Test func severalOtherInviteesKeepAnderen() {
        let metadata = RecordingMetadata(startedAt: start, invitees: [Participant(name: "Mark"), Participant(name: "Kees")])
        #expect(SpeakerNames.forMeeting(metadata, myName: "Sanne").others == nil)
    }

    /// The Teams window title can be a meeting name, so it never names a person.
    @Test func theCallTitleIsNotAPerson() {
        var metadata = RecordingMetadata(startedAt: start, title: "My meeting", isAdHoc: true)
        metadata.callTitle = "My meeting"
        let names = SpeakerNames.forMeeting(metadata, myName: "Sanne")
        #expect(names.others == nil)
        #expect(names.knownPeople == ["Sanne"])
    }

    @Test func aNameSetByHandWins() {
        var metadata = RecordingMetadata(startedAt: start, invitees: [Participant(name: "Mark")])
        metadata.othersName = "Mark W."
        #expect(SpeakerNames.forMeeting(metadata, myName: nil).others == "Mark W.")
    }

    @Test func othersNameIsStoredAndOldMetadataStillLoads() throws {
        var metadata = RecordingMetadata(startedAt: start)
        metadata.othersName = "Mark"
        let decoded = try JSONDecoder().decode(RecordingMetadata.self, from: JSONEncoder().encode(metadata))
        #expect(decoded.othersName == "Mark")
        let old = try JSONDecoder().decode(RecordingMetadata.self, from: Data(#"{"startedAt":0,"invitees":[]}"#.utf8))
        #expect(old.othersName == nil)
    }

    @Test func transcriptAndPromptUseTheNames() {
        let transcript = Transcript(segments: [
            TranscriptSegment(speaker: .others, start: 0, end: 1, text: "Hoi."),
            TranscriptSegment(speaker: .me, start: 2, end: 3, text: "Hallo."),
        ], engine: "", language: "nl", createdAt: start)
        let names = SpeakerNames(me: "Sanne", others: "Mark")

        #expect(transcript.markdown(names: names) == "[00:00] **Mark:** Hoi.\n\n[00:02] **Sanne:** Hallo.")
        #expect(transcript.compactLines(names: names) == ["[00:00] Mark: Hoi.", "[00:02] Sanne: Hallo."])
        let user = SummaryPrompt.messages(instructions: "", metadata: RecordingMetadata(startedAt: start), transcript: "", names: names)[1].content
        #expect(user.contains("Recorded by (\"Me\"): Sanne"))
        #expect(user.contains("Other speaker (\"Others\"): Mark"))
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

        #expect(transcript.speakingTime(names: SpeakerNames(me: "Sanne", numbered: [2: "Mark"])) == [
            SpeakerTime(name: "Sanne", seconds: 10),
            SpeakerTime(name: "Mark", seconds: 60),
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
