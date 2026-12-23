import AppKit
import SwiftUI
import TeamsRecorderCore

/// Measures how long the main thread is stuck per action in the meetings window, with a made-up meeting of two hours.
/// Run with `TeamsRecorder --check-responsiveness` (a release build gives real numbers). No real data, no permissions.
@MainActor
enum ResponsivenessCheck {
    /// Above this an action feels slow.
    private static let limit = 0.25

    private final class Shown: ObservableObject {
        @Published var recording: Recording
        init(_ recording: Recording) { self.recording = recording }
    }

    private struct Host: View {
        @ObservedObject var shown: Shown
        @ObservedObject var controller: RecordingController
        let transcription: TranscriptionService
        let summaries: SummaryService

        var body: some View {
            RecordingDetailView(
                recording: shown.recording, activeControls: nil, channels: controller.channels, store: controller.store,
                transcription: transcription, summaries: summaries, onRename: { _ in },
                naming: SpeakerNaming(setOthersName: { _ in }, setSpeakerNames: { _ in }),
                linking: MeetingLinking(candidates: { [] }, link: { _ in })
            )
            .id(shown.recording.id)
        }
    }

    static func run() -> Never {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TeamsRecorderCheck-\(UUID().uuidString)")
        let previousTab = UserDefaults.standard.string(forKey: "detailTab")
        var slow: [String] = []
        do {
            let store = RecordingStore(root: root)
            let long = try longMeeting(in: store, startedAt: Date(timeIntervalSince1970: 1_700_000_000))
            let other = try longMeeting(in: store, startedAt: Date(timeIntervalSince1970: 1_700_100_000))
            let settings = SettingsStore(persistent: false), models = ModelLibrary()
            let controller = RecordingController(store: store, watchForCalls: false)
            let transcription = TranscriptionService(store: store, settings: settings, models: models)
            let summaries = SummaryService(store: store, settings: settings, models: models)
            UserDefaults.standard.set(DetailTab.details.rawValue, forKey: "detailTab")

            let shown = Shown(long)
            let window = NSWindow(contentRect: CGRect(x: -10_000, y: -10_000, width: 900, height: 800),
                                  styleMask: [.titled, .resizable], backing: .buffered, defer: false)
            func measure(_ name: String, _ action: () -> Void) {
                let seconds = longestStall(action)
                print("\(seconds > limit ? "SLOW" : "ok  ") \(Int(seconds * 1000)) ms  \(name)")
                if seconds > limit { slow.append(name) }
            }
            func open(_ tab: DetailTab) { UserDefaults.standard.set(tab.rawValue, forKey: "detailTab") }

            measure("open the window") {
                window.contentView = NSHostingView(rootView: Host(shown: shown, controller: controller, transcription: transcription, summaries: summaries))
                window.orderFrontRegardless()
            }
            measure("tab Transcript, first time") { open(.transcript) }
            measure("progress tick on Transcript") { transcription.objectWillChange.send() }
            measure("other meeting on Transcript") { shown.recording = other }
            measure("tab Summary, first time") { open(.summary) }
            measure("progress tick on Summary") { summaries.objectWillChange.send() }
            measure("tab Transcript, again") { open(.transcript) }
            measure("resize on Transcript") { window.setContentSize(CGSize(width: 1000, height: 820)) }
            measure("tab Details, again") { open(.details) }
            measure("list of meetings read again") { controller.refreshRecordings() }
        } catch {
            print("Responsiveness check failed: \(error)")
            exit(1)
        }
        UserDefaults.standard.set(previousTab, forKey: "detailTab")
        try? FileManager.default.removeItem(at: root)
        print(slow.isEmpty ? "Responsiveness check passed" : "Responsiveness check failed: \(slow.count) slow")
        exit(slow.isEmpty ? 0 : 1)
    }

    /// The longest time the main run loop was busy without a pause, from the action until half a second after it.
    private static func longestStall(_ action: () -> Void) -> TimeInterval {
        var longest = 0.0
        var busySince = CACurrentMediaTime()
        let observer = CFRunLoopObserverCreateWithHandler(nil, CFRunLoopActivity([.beforeWaiting, .afterWaiting]).rawValue, true, .max) { _, activity in
            if activity == .afterWaiting { busySince = CACurrentMediaTime() } else { longest = max(longest, CACurrentMediaTime() - busySince) }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
        action()
        RunLoop.main.run(until: Date().addingTimeInterval(0.6))
        CFRunLoopRemoveObserver(CFRunLoopGetMain(), observer, .commonModes)
        return longest
    }

    private static func longMeeting(in store: RecordingStore, startedAt: Date) throws -> Recording {
        var recording = try store.createRecording(startedAt: startedAt)
        recording.metadata.endedAt = startedAt.addingTimeInterval(7200)
        recording.metadata.title = "Demo"
        try store.save(recording)
        let words = ["planning", "klant", "vrijdag", "demo", "release", "test", "sprint", "vraag", "team", "budget", "scherm", "zoeken"]
        let segments = (0..<1500).map { index in
            TranscriptSegment(speaker: index % 3 == 0 ? .me : .others, start: Double(index) * 4.8, end: Double(index) * 4.8 + 4.5,
                              text: (0..<(6 + index % 20)).map { words[(index * 7 + $0 * 5) % words.count] }.joined(separator: " ") + ".",
                              otherSpeaker: index % 3 == 0 ? nil : 1 + index % 4)
        }
        try store.saveTranscript(Transcript(segments: segments, engine: "demo", language: "nl", createdAt: startedAt), for: recording)
        let markdown = (0..<12).map { "## Onderwerp \($0)\n" + (0..<10).map { "- **Punt \($0)**: planning en release van de demo voor het team op vrijdag." }.joined(separator: "\n") }.joined(separator: "\n\n")
        try store.saveSummary(Summary(markdown: markdown, engine: "demo", createdAt: startedAt, language: "nl"), for: recording)
        return recording
    }
}
