import Testing
@testable import TeamsRecorderCore

/// A made-up microphone: the real one cannot run in a test, and its failures are what this is about.
private final class FakeEngine: RecordingEngine {
    struct StartFailed: Error {}
    let echoCancellation: Bool
    private let fails: Bool
    private(set) var source: Int?
    private(set) var stops = 0
    var isRunning = false

    init(echoCancellation: Bool, fails: Bool) {
        self.echoCancellation = echoCancellation
        self.fails = fails
    }

    func start(source: Int) throws {
        self.source = source
        if fails { throw StartFailed() }
        isRunning = true
    }

    func stop() {
        stops += 1
        isRunning = false
    }
}

struct EngineSwitcherTests {
    private final class Lab {
        var made: [FakeEngine] = []
        var echoFails = false
        var plainFails = false
        var wantsEcho = true
        lazy var switcher = EngineSwitcher<FakeEngine>(wantsEchoCancellation: { self.wantsEcho }) { echo in
            let engine = FakeEngine(echoCancellation: echo, fails: echo ? self.echoFails : self.plainFails)
            self.made.append(engine)
            return engine
        }
    }

    @Test func startsOnceWithEchoCancellation() throws {
        let lab = Lab()
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [true])
        #expect(lab.switcher.current === lab.made[0])
    }

    @Test func withoutEchoCancellationItIsNotTried() throws {
        let lab = Lab()
        lab.wantsEcho = false
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [false])
    }

    @Test func recordsWithoutEchoCancellationWhenThatDoesNotStart() throws {
        let lab = Lab()
        lab.echoFails = true
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [true, false])
        #expect(lab.made[0].stops == 1)
        #expect(lab.switcher.current === lab.made[1])
        #expect(lab.made.compactMap(\.source) == [1, 2])
    }

    @Test func aRestartFallsBackTheSameWayAsTheFirstStart() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.echoFails = true
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [true, true, false])
        #expect(lab.switcher.current === lab.made[2])
    }

    @Test func theOldEngineRecordsUntilTheNewOneDelivers() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.switcher.delivered(source: 1)
        try lab.switcher.start()
        #expect(lab.made[0].isRunning)
        lab.switcher.delivered(source: lab.switcher.source)
        #expect(!lab.made[0].isRunning)
        #expect(lab.made[1].isRunning)
    }

    @Test func theOldEngineGoesOnWhenNothingElseStarts() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.switcher.delivered(source: 1)
        lab.echoFails = true
        lab.plainFails = true
        #expect(throws: FakeEngine.StartFailed.self) { try lab.switcher.start() }
        #expect(lab.made[0].isRunning)
        // The next attempt works, and only then the first engine may stop.
        lab.plainFails = false
        try lab.switcher.start()
        #expect(lab.made[0].isRunning)
        lab.switcher.delivered(source: lab.switcher.source)
        #expect(lab.made.filter(\.isRunning).count == 1)
    }

    @Test func anEngineThatStoppedByItselfIsReplaced() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.made[0].isRunning = false
        try lab.switcher.start()
        #expect(lab.switcher.outgoing.isEmpty)
        #expect(lab.switcher.current === lab.made[1])
    }

    @Test func stopEndsEveryEngineAndHandsThemOver() throws {
        let lab = Lab()
        lab.echoFails = true
        try lab.switcher.start()
        try lab.switcher.start()
        let stopped = lab.switcher.stop()
        #expect(stopped.count == lab.made.count)
        #expect(lab.made.filter(\.isRunning).isEmpty)
        #expect(lab.switcher.current == nil)
    }

    @Test func echoCancellationThatDeliversNothingIsLeftOut() throws {
        let lab = Lab()
        try lab.switcher.start()
        try lab.switcher.start(afterSilence: true)
        #expect(lab.made.map(\.echoCancellation) == [true, false])
        #expect(lab.made.map(\.isRunning) == [false, true])
    }

    @Test func afterASwitchTheOldMicrophoneRecordsUntilTheOneWithoutEchoCancellationDelivers() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.switcher.delivered(source: 1)
        try lab.switcher.start()
        try lab.switcher.start(afterSilence: true)
        #expect(lab.made.map(\.echoCancellation) == [true, true, false])
        #expect(lab.made.map(\.isRunning) == [true, false, true])
        lab.switcher.delivered(source: 3)
        #expect(lab.made.map(\.isRunning) == [false, false, true])
    }

    @Test func echoCancellationThatWorkedIsTriedAgainAfterSilence() throws {
        let lab = Lab()
        try lab.switcher.start()
        lab.switcher.delivered(source: 1)
        try lab.switcher.start(afterSilence: true)
        #expect(lab.made.map(\.echoCancellation) == [true, true])
    }

    @Test func anotherDeviceBeforeTheFirstAudioKeepsEchoCancellation() throws {
        let lab = Lab()
        try lab.switcher.start()
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [true, true])
    }

    @Test func anotherDeviceLaterGetsEchoCancellationAgain() throws {
        let lab = Lab()
        try lab.switcher.start()
        try lab.switcher.start(afterSilence: true)
        lab.switcher.delivered(source: 2)
        try lab.switcher.start()
        #expect(lab.made.map(\.echoCancellation) == [true, false, true])
    }

    @Test func aLateNoticeOfAReplacedEngineChangesNothing() throws {
        let lab = Lab()
        try lab.switcher.start()
        try lab.switcher.start()
        lab.switcher.delivered(source: 1)
        try lab.switcher.start(afterSilence: true)
        #expect(lab.made.map(\.echoCancellation) == [true, true, false])
    }
}
