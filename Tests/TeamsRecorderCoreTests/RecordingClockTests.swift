import Testing
@testable import TeamsRecorderCore

struct RecordingClockTests {
    @Test func showsMinutesAndSecondsUnderAnHour() {
        #expect(RecordingClock.text(245) == "4:05")
        #expect(RecordingClock.text(0) == "0:00")
    }

    @Test func showsHoursPastAnHour() {
        #expect(RecordingClock.text(3729) == "1:02:09")
    }

    @Test func treatsANegativeTimeAsZero() {
        #expect(RecordingClock.text(-3) == "0:00")
    }
}
