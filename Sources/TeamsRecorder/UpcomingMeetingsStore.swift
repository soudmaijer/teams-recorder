import Combine
import Foundation
import TeamsRecorderCore

/// Today's meetings still to come, from Outlook and the macOS calendar.
/// Reads the calendars every 5 minutes; every minute it drops the meetings that ended.
@MainActor
final class UpcomingMeetingsStore: ObservableObject {
    @Published private(set) var meetings: [CalendarMeeting] = []
    @Published private(set) var isReading = false

    private let graphAccount: GraphAccount
    private let calendar = CalendarLookup()
    private var outlook: [CalendarMeeting] = []
    private var macCalendar: [CalendarMeeting] = []
    private var lastRead: Date?
    private var timer: Timer?
    private var signInWatch: AnyCancellable?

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
        // A new or removed Outlook account changes today's meetings without waiting for the next 5-minute read.
        signInWatch = graphAccount.$sessions.map { $0.map(\.id) }.removeDuplicates().dropFirst()
            .sink { [weak self] _ in Task { @MainActor in await self?.read() } }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.tick() }
        }
    }

    func stopWatching() {
        timer?.invalidate()
        timer = nil
        signInWatch = nil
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

    /// The refresh button: reads the calendars now.
    func refresh() {
        guard readsCalendars, !isReading else { return }
        Task { await read() }
    }

    private func read() async {
        isReading = true
        defer { isReading = false }
        lastRead = Date()
        macCalendar = MeetingMatcher.candidates(fromMacCalendar: calendar.meetings(around: Date()))
        outlook = GraphMeetingMatcher.meetings(from: await graphAccount.todayEvents())
        update()
    }

    private func update() {
        meetings = UpcomingMeetings.today(outlook: outlook, macCalendar: macCalendar, now: Date())
    }
}
