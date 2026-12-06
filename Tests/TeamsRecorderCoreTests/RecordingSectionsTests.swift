import Foundation
import Testing
@testable import TeamsRecorderCore

struct RecordingSectionsTests {
    var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Amsterdam")!
        return calendar
    }

    let now = ISO8601DateFormatter().date(from: "2026-12-05T15:00:00Z")!

    func recording(_ id: String, hoursAgo: Double, title: String? = nil, invitees: [Participant] = []) -> Recording {
        Recording(
            folder: URL(fileURLWithPath: "/tmp/\(id)"),
            metadata: RecordingMetadata(startedAt: now - hoursAgo * 3600, title: title, invitees: invitees)
        )
    }

    @Test func groupsByDay() {
        let recordings = [
            recording("a", hoursAgo: 1),
            recording("b", hoursAgo: 2),
            recording("c", hoursAgo: 24),
            recording("d", hoursAgo: 72),
        ]
        let sections = RecordingSections.group(recordings, now: now, calendar: calendar, locale: Locale(identifier: "nl_NL"))

        #expect(sections.map(\.title) == ["Vandaag", "Gisteren", "woensdag 2 december 2026"])
        #expect(sections[0].recordings.map(\.id) == ["a", "b"])
    }

    @Test func filtersOnTitleAndParticipant() {
        let recordings = [
            recording("a", hoursAgo: 1, title: "Sprint review"),
            recording("b", hoursAgo: 2, title: "Klantoverleg", invitees: [Participant(name: "Jan Jansen", email: "jan@example.com")]),
        ]

        #expect(RecordingSections.filter(recordings, query: "sprint").map(\.id) == ["a"])
        #expect(RecordingSections.filter(recordings, query: "jansen").map(\.id) == ["b"])
        #expect(RecordingSections.filter(recordings, query: " ").count == 2)
    }

    @Test func untitledRecordingShowsDefaultTitle() {
        #expect(recording("a", hoursAgo: 1).metadata.displayTitle == "Teams-call")
    }

    @Test func participantsListOrganizerFirstWithoutDuplicates() {
        let organizer = Participant(name: "Piet", email: "piet@example.com")
        let metadata = RecordingMetadata(
            startedAt: now,
            organizer: organizer,
            invitees: [Participant(name: "Piet", email: "PIET@example.com"), Participant(name: "Kees")]
        )
        #expect(metadata.participants.map(\.name) == ["Piet", "Kees"])
    }

    @Test func decodesMetadataWithoutNewFields() throws {
        let json = #"{"startedAt":"2026-12-05T10:00:00Z"}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let metadata = try decoder.decode(RecordingMetadata.self, from: Data(json.utf8))
        #expect(metadata.invitees.isEmpty)
        #expect(metadata.title == nil)
        #expect(!metadata.isAdHoc)
    }
}
