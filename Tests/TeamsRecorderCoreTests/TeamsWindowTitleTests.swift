import Testing
@testable import TeamsRecorderCore

struct TeamsWindowTitleTests {
    @Test func picksMeetingWindowAndStripsSuffix() {
        let titles = ["Chat | Microsoft Teams", "Sprint review | Microsoft Teams"]
        #expect(TeamsWindowTitle.meetingTitle(from: titles) == "Sprint review")
    }

    @Test func returnsNilWithOnlyGenericWindows() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Microsoft Teams", "Agenda | Microsoft Teams", ""]) == nil)
    }

    @Test func keepsTitleWithoutSuffix() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Klantoverleg Acme"]) == "Klantoverleg Acme")
    }

    @Test func skipsJoinScreen() {
        #expect(TeamsWindowTitle.meetingTitle(from: ["Deelnemen aan vergadering | Microsoft Teams"]) == nil)
        #expect(TeamsWindowTitle.meetingTitle(from: ["Join meeting | Microsoft Teams", "Klantoverleg"]) == "Klantoverleg")
    }
}
