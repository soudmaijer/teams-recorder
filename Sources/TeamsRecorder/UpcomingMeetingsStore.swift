import Foundation
import TeamsRecorderCore

/// Today's meetings still to come, from Outlook and the macOS calendar.
/// Reads the calendars every 5 minutes; every minute it drops the meetings that ended.
@MainActor
final class UpcomingMeetingsStore: ObservableObject {
    @Published private(set) var meetings: [CalendarMeeting] = []

    private let graphAccount: GraphAccount
    private let calendar = CalendarLookup()
    private var outlook: [CalendarMeeting] = []
    private var macCalendar: [CalendarMeeting] = []
    private var lastRead: Date?
    private var timer: Timer?

    private let readsCalendars: Bool

    /// `readsCalendars` is false only for screenshots, which must show made-up data.
    init(graphAccount: GraphAccount, readsCalendars: Bool = true, demoMeetings: [CalendarMeeting] = []) {
        self.graphAccount = graphAccount
        self.readsCalendars = readsCalendars
        meetings = demoMeetings
    }

    func startWatching() {
        guard readsCalendars else { return }
        Task { await read() }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
    }

    func meeting(withID id: String?) -> CalendarMeeting? {
        meetings.first { $0.id == id }
    }

    private func tick() async {
        if let lastRead, Date().timeIntervalSince(lastRead) < 5 * 60 {
            update()
        } else {
            await read()
        }
    }

    private func read() async {
        lastRead = Date()
        macCalendar = MeetingMatcher.candidates(fromMacCalendar: calendar.meetings(around: Date()))
        outlook = GraphMeetingMatcher.meetings(from: await graphAccount.todayEvents())
        update()
    }

    private func update() {
        meetings = UpcomingMeetings.today(outlook: outlook, macCalendar: macCalendar, now: Date())
    }
}
