import Testing
@testable import TeamsRecorderCore

struct SystemDialogTests {
    @Test func quickCallShowedNoDialog() {
        #expect(!SystemDialog.probablyShown(callDuration: 0.01))
    }

    @Test func callThatWaitedForYouShowedADialog() {
        #expect(SystemDialog.probablyShown(callDuration: 3))
    }
}
