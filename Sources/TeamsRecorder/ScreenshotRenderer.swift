import AppKit
import AVFoundation
import SwiftUI
import TeamsRecorderCore

/// Renders the app's windows with made-up demo data to PNG files, for the README.
/// Run with `TeamsRecorder --screenshots <directory>`; the app exits when done.
/// Nothing is recorded and no permissions are needed: the views are drawn off screen.
@MainActor
enum ScreenshotRenderer {
    static func run(outputDirectory: URL) -> Never {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        do {
            try FileManager.default.createDirectory(at: outputDirectory, withIntermediateDirectories: true)
            let root = FileManager.default.temporaryDirectory.appendingPathComponent("TeamsRecorderDemo-\(UUID().uuidString)")
            let store = RecordingStore(root: root)
            try DemoData.fill(store)

            let settings = SettingsStore(persistent: false)
            settings.myName = "Sanne de Boer"   // demo name: never the name of the macOS account
            let models = ModelLibrary()
            let controller = RecordingController(store: store, watchForCalls: false)
            let transcription = TranscriptionService(store: store, settings: settings, models: models)
            let summaries = SummaryService(store: store, settings: settings, models: models)

            // One picture per tab of the meeting view; the tab is read from UserDefaults like in the app.
            let previousTab = UserDefaults.standard.string(forKey: "detailTab")
            for (tab, file) in [(DetailTab.details, "meetings.png"), (.transcript, "transcript.png"), (.summary, "summary.png")] {
                UserDefaults.standard.set(tab.rawValue, forKey: "detailTab")
                try render(
                    RecordingsView(controller: controller, transcription: transcription, summaries: summaries,
                                   upcoming: UpcomingMeetingsStore(graphAccount: GraphAccount(persistent: false), readsCalendars: false, demoMeetings: demoUpcoming)),
                    size: CGSize(width: 1180, height: 820),
                    to: outputDirectory.appendingPathComponent(file),
                    withToolbar: true
                )
            }
            UserDefaults.standard.set(previousTab, forKey: "detailTab")
            try render(
                SettingsView(settings: settings, updater: Updater(isRecording: { false }), models: models, transcription: transcription, summaries: summaries, graphAccount: GraphAccount(persistent: false)).transcriptionTab,
                size: CGSize(width: 600, height: 620),
                to: outputDirectory.appendingPathComponent("settings.png")
            )
            let graphAccount = GraphAccount(persistent: false)
            graphAccount.useOfficeTenant("3f2a9c1e-7b4d-4e8a-9c61-2d5f8e0b7a14")   // made-up demo ID
            try render(
                OutlookTeamsTab(account: graphAccount),
                size: CGSize(width: 600, height: 620),
                to: outputDirectory.appendingPathComponent("outlook-teams.png")
            )
            let channels = LiveChannels()
            channels.teams = ChannelState(deviceName: "AirPods Pro", sampleRate: 16_000, level: 0.7)
            channels.microphone = ChannelState(deviceName: "AirPods Pro", sampleRate: 24_000, level: 0.25)
            try render(
                LiveChannelsSection(channels: channels).padding(24),
                size: CGSize(width: 600, height: 220),
                to: outputDirectory.appendingPathComponent("channels.png")
            )
            if ProcessInfo.processInfo.environment["SCREENSHOTS_DIALOGS"] == "1" {
                // Only to review the dialogs; not in the README.
                let options = TranscriptOptions(choice: transcription.defaultChoice, speakerThreshold: transcription.defaultSpeakerThreshold)
                try render(
                    StartDialog(title: String(localized: "Transcriberen"), startTitle: String(localized: "Begin met transcriberen"), canStart: true, onStart: {}) {
                        EngineChoicePicker(groups: transcription.choices, selection: .constant(options.choice), fillsRow: true)
                        Picker("Taal", selection: .constant(TranscriptionLanguage.automatic)) {
                            ForEach(TranscriptionLanguage.allCases) { Text($0.label).tag($0) }
                        }
                        SpeakerThresholdSlider(threshold: .constant(options.speakerThreshold))
                        Text("Komt één persoon als twee sprekers in het transcript, schuif dan naar Minder sprekers. Geldt alleen voor deze meeting; de standaard staat in Instellingen.")
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    },
                    size: CGSize(width: 600, height: 330),
                    to: outputDirectory.appendingPathComponent("transcribe-dialog.png")
                )
                try render(
                    StartDialog(title: String(localized: "Samenvatten"), startTitle: String(localized: "Begin met samenvatten"), canStart: true, onStart: {}) {
                        Picker("Taal", selection: .constant(SummaryLanguage.Choice.automatic)) {
                            Text("Automatisch (zelfde als transcript)").tag(SummaryLanguage.Choice.automatic)
                        }
                        FocusEditor(text: .constant("Training voor Sanne de Boer. Geef per student de feedback die ze kreeg."))
                    },
                    size: CGSize(width: 600, height: 360),
                    to: outputDirectory.appendingPathComponent("summarize-dialog.png")
                )
                try render(
                    ReplaceDialog(text: "Sanne de Boer gaf feedback. Sanne presenteerde.") { _, _, _ in },
                    size: CGSize(width: 600, height: 330),
                    to: outputDirectory.appendingPathComponent("replace-dialog.png")
                )
                let day = Calendar.current.startOfDay(for: Date())
                let demoMeetings = [
                    CalendarMeeting(title: "Intake oefenen", start: day.addingTimeInterval(14 * 3600), end: day.addingTimeInterval(15 * 3600),
                                    organizer: nil, invitees: [Participant(name: "Sanne de Boer")], isTeamsMeeting: true, joinURL: nil),
                    CalendarMeeting(title: "Presentatie modules", start: day.addingTimeInterval(15.5 * 3600), end: day.addingTimeInterval(16.5 * 3600),
                                    organizer: nil, invitees: [], isTeamsMeeting: true, joinURL: nil),
                ]
                var demoMetadata = RecordingMetadata(startedAt: day.addingTimeInterval(14 * 3600 + 240), endedAt: day.addingTimeInterval(16.8 * 3600), isAdHoc: true)
                demoMetadata.callTitle = "Microsoft Teams-vergadering"
                try render(
                    LinkMeetingDialog(metadata: demoMetadata, linking: MeetingLinking(candidates: { demoMeetings }, link: { _ in })),
                    size: CGSize(width: 600, height: 300),
                    to: outputDirectory.appendingPathComponent("link-dialog.png")
                )
                let providerSettings = SettingsStore(persistent: false)
                providerSettings.addProvider(name: "OpenRouter", baseURL: "https://openrouter.ai/api/v1")
                if let demo = providerSettings.providers.first { providerSettings.setAPIKey(" sk-or-v1-demo0000000000000000abcd\n", for: demo.id) }
                providerSettings.addProvider(name: "Gateway", baseURL: "https://gateway.example/anthropic")
                providerSettings.providers[providerSettings.providers.count - 1].api = .anthropicMessages
                providerSettings.providers[providerSettings.providers.count - 1].keyHeader = "api-key"
                try render(ProvidersTab(settings: providerSettings), size: CGSize(width: 600, height: 1350),
                           to: outputDirectory.appendingPathComponent("providers.png"))
                // Demo errors only: the real log is never read in this mode.
                let demoLog = ErrorLog(store: ErrorLogStore(file: nil))
                demoLog.record(AppError(area: .summary, title: String(localized: "De API-sleutel is geweigerd"),
                                        fix: String(localized: "Controleer de sleutel in Instellingen › Providers."), detail: "HTTP 401/403"))
                demoLog.record(AppError.from(ExternalToolFailure(tool: "whisper-cli", kind: .failed("exit 6: dyld[812]: Library not loaded: @rpath/libwhisper.1.dylib"),
                                                                 brewPackage: "whisper-cpp", executablePath: "/opt/homebrew/Cellar/whisper.cpp/1.9.6/bin/whisper-cli"),
                                             area: .transcription))
                demoLog.record(AppError.from(URLError(.notConnectedToInternet), area: .summary))
                try render(ErrorLogTab(log: demoLog), size: CGSize(width: 600, height: 620),
                           to: outputDirectory.appendingPathComponent("error-log.png"))
                try render(ErrorView(error: demoLog.entries[1].appError).padding(20), size: CGSize(width: 600, height: 120),
                           to: outputDirectory.appendingPathComponent("error-view.png"))
                let changelog = (try? String(contentsOfFile: "CHANGELOG.md", encoding: .utf8)).map(Changelog.parse) ?? []
                try render(ReleaseNotesSheet(entries: Array(changelog.prefix(3))), size: CGSize(width: 520, height: 460),
                           to: outputDirectory.appendingPathComponent("release-notes.png"))
                if let meeting = demoUpcoming.first {
                    try render(UpcomingMeetingDetailView(meeting: meeting), size: CGSize(width: 700, height: 700),
                               to: outputDirectory.appendingPathComponent("upcoming-detail.png"))
                }
                try render(
                    SettingsView(settings: settings, updater: Updater(isRecording: { false }), models: models, transcription: transcription, summaries: summaries, graphAccount: GraphAccount(persistent: false)).summaryTab,
                    size: CGSize(width: 600, height: 700),
                    to: outputDirectory.appendingPathComponent("settings-summary.png")
                )
            }
            try render(MenuMockup(), size: CGSize(width: 600, height: 320), to: outputDirectory.appendingPathComponent("menu.png"))
            let demoChannels = LiveChannels()
            demoChannels.teams = ChannelState(deviceName: "MacBook Pro-luidsprekers", sampleRate: 48_000, level: 0.55)
            demoChannels.microphone = ChannelState(deviceName: "AirPods Pro", sampleRate: 24_000, level: 0.3)
            for collapsed in [false, true] {
                let state = FloatingRecorderState()
                let wasCollapsed = state.isCollapsed
                state.isCollapsed = collapsed
                try render(FloatingRecorderView(controller: controller, channels: demoChannels, state: state).padding(10),
                           size: CGSize(width: 320, height: 130),
                           to: outputDirectory.appendingPathComponent(collapsed ? "floating-collapsed.png" : "floating.png"))
                state.isCollapsed = wasCollapsed
            }
            try? FileManager.default.removeItem(at: root)
            print("Screenshots written to \(outputDirectory.path)")
            exit(0)
        } catch {
            print("Screenshots failed: \(error)")
            exit(1)
        }
    }

    /// - Parameter withToolbar: draws the window's title bar and toolbar too (tabs, search), like the
    ///   app window. The other pictures show only content.
    private static func render<Content: View>(_ view: Content, size: CGSize, to file: URL, withToolbar: Bool = false) throws {
        let window = NSWindow(
            contentRect: CGRect(origin: CGPoint(x: -10_000, y: -10_000), size: size),
            styleMask: withToolbar ? [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView] : [.titled, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.titlebarAppearsTransparent = true
        // Always light and opaque: the README must look the same whatever the appearance of this Mac,
        // and a transparent detail pane is unreadable on GitHub's dark theme.
        // SCREENSHOTS_DARK=1 renders a dark preview to review a design; the README stays light.
        let dark = ProcessInfo.processInfo.environment["SCREENSHOTS_DARK"] == "1"
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        let hosting = NSHostingView(rootView: view
            .frame(width: size.width, height: size.height)
            .background(Color(nsColor: .windowBackgroundColor))
            .environment(\.colorScheme, dark ? .dark : .light))
        if withToolbar {
            // Lets SwiftUI's .toolbar and .searchable build the window toolbar, as in the app.
            hosting.sceneBridgingOptions = .all
            window.toolbarStyle = .unified
        }
        window.contentView = hosting
        window.orderFrontRegardless()
        // Let SwiftUI lay out, load lists and run onAppear before drawing.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))

        // Liquid Glass (sidebar, selected tab) is drawn by the window server, not by the views:
        // cacheDisplay leaves it out. A window capture by the window server includes it.
        if withToolbar, captureWindow(window, to: file) {
            window.close()
            return
        }
        // The frame view holds the title bar and toolbar; the content view only the content.
        guard let content = withToolbar ? window.contentView?.superview : window.contentView,
              let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)
        else { throw CocoaError(.fileWriteUnknown) }
        content.cacheDisplay(in: content.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
        try png.write(to: file)
        window.close()
    }

    /// Captures one window with `screencapture`, without its shadow. False when that fails,
    /// for example without the Screen Recording permission.
    private static func captureWindow(_ window: NSWindow, to file: URL) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-x", "-o", "-l", String(window.windowNumber), file.path]
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0 && FileManager.default.fileExists(atPath: file.path)
    }
}

/// Made-up meetings, people and conversations. No real data.
private enum DemoData {
    static func fill(_ store: RecordingStore) throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        func at(_ dayOffset: Int, _ hour: Int, _ minute: Int) -> Date {
            calendar.date(byAdding: DateComponents(day: dayOffset, hour: hour, minute: minute), to: today)!
        }

        let anna = Participant(name: "Anna de Vries", email: "anna@example.com")
        let mark = Participant(name: "Mark Jansen", email: "mark@example.com")
        let sofie = Participant(name: "Sofie Bakker", email: "sofie@example.com")
        let tom = Participant(name: "Tom Visser", email: "tom@example.com")

        let english = AppLanguage.current == AppLanguage.english
        try add(store, start: at(-2, 14, 0), minutes: 25, title: english ? "Architecture sync" : "Architectuur-sync", organizer: tom, invitees: [mark])
        try add(store, start: at(-1, 11, 30), minutes: 8, title: nil, organizer: nil, invitees: [], adHoc: true)
        try add(store, start: at(-1, 9, 0), minutes: 45, title: english ? "Acme customer meeting" : "Klantoverleg Acme", organizer: sofie, invitees: [anna, tom])
        try add(store, start: at(0, 13, 2), minutes: 4, title: "Mark Jansen", organizer: nil, invitees: [], adHoc: true)
        let review = try add(
            store, start: at(0, 10, 0), minutes: 32, title: "Sprint review", organizer: anna, invitees: [mark, sofie, tom]
        )
        // Newest meeting is shown first; give the sprint review the newest start so it is selected.
        var selected = review
        selected.metadata.startedAt = at(0, 15, 0)
        selected.metadata.endedAt = at(0, 15, 32)
        try store.save(selected)

        try store.saveTranscript(english ? englishTranscript : transcript, for: selected)
        try store.saveSummary(Summary(markdown: english ? englishSummary : summary, engine: "OpenRouter: anthropic/claude-sonnet-5.5", createdAt: Date(), language: english ? "en" : "nl"), for: selected)
    }

    @discardableResult
    private static func add(
        _ store: RecordingStore, start: Date, minutes: Double, title: String?,
        organizer: Participant?, invitees: [Participant], adHoc: Bool = false
    ) throws -> Recording {
        var recording = try store.createRecording(startedAt: start)
        recording.metadata.endedAt = start.addingTimeInterval(minutes * 60)
        recording.metadata.title = title
        recording.metadata.organizer = organizer
        recording.metadata.invitees = invitees
        recording.metadata.isAdHoc = adHoc
        try store.save(recording)
        try writeSilence(to: recording.teamsAudioFile, seconds: minutes * 60)
        try writeSilence(to: recording.microphoneAudioFile, seconds: minutes * 60)
        return recording
    }

    /// A short silent file, so the player shows the real duration control.
    private static func writeSilence(to url: URL, seconds: Double) throws {
        // The same AAC settings as a real recording: an .aac file cannot hold raw PCM.
        let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1)!
        let file = try AVAudioFile(forWriting: url, settings: aacSettings(for: format))
        let frames = AVAudioFrameCount(min(seconds, 2) * format.sampleRate)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames)!
        buffer.frameLength = frames
        try file.write(from: buffer)
    }

    static let transcript = Transcript(
        segments: [
            TranscriptSegment(speaker: .others, start: 4, end: 9, text: "Goedemorgen allemaal. Zullen we beginnen met de demo van de nieuwe zoekfunctie?"),
            TranscriptSegment(speaker: .me, start: 10, end: 16, text: "Ja, ik deel mijn scherm. Je kunt nu zoeken op onderwerp en op deelnemer."),
            TranscriptSegment(speaker: .others, start: 17, end: 22, text: "Mooi. Werkt dat ook voor meetings van vorige maand?"),
            TranscriptSegment(speaker: .me, start: 23, end: 28, text: "Ja, alle opnames worden doorzocht. Het blijft snel, ook met honderden meetings."),
            TranscriptSegment(speaker: .others, start: 30, end: 37, text: "Dan stel ik voor dat we dit vrijdag uitrollen. Mark, kun jij de release notes schrijven?"),
            TranscriptSegment(speaker: .others, start: 38, end: 41, text: "Doe ik, dan heb je ze donderdag."),
            TranscriptSegment(speaker: .me, start: 42, end: 47, text: "Eén open punt: willen we de export naar PDF nog in deze sprint?"),
        ],
        engine: "Lokaal: large-v3-turbo",
        language: "nl",
        createdAt: Date()
    )

    static let englishTranscript = Transcript(
        segments: [
            TranscriptSegment(speaker: .others, start: 4, end: 9, text: "Good morning everyone. Shall we start with the demo of the new search feature?"),
            TranscriptSegment(speaker: .me, start: 10, end: 16, text: "Yes, I'll share my screen. You can now search by subject and by participant."),
            TranscriptSegment(speaker: .others, start: 17, end: 22, text: "Nice. Does that also work for meetings from last month?"),
            TranscriptSegment(speaker: .me, start: 23, end: 28, text: "Yes, all recordings are searched. It stays fast, even with hundreds of meetings."),
            TranscriptSegment(speaker: .others, start: 30, end: 37, text: "Then I suggest we roll this out on Friday. Mark, can you write the release notes?"),
            TranscriptSegment(speaker: .others, start: 38, end: 41, text: "Will do, you'll have them on Thursday."),
            TranscriptSegment(speaker: .me, start: 42, end: 47, text: "One open point: do we still want the PDF export in this sprint?"),
        ],
        engine: "Lokaal: parakeet-v3",
        language: "auto",
        createdAt: Date(),
        tracks: [
            TrackTranscription(speaker: .others, language: "en", model: "parakeet-v3"),
            TrackTranscription(speaker: .me, language: "en", model: "parakeet-v3"),
        ]
    )

    static let englishSummary = """
        ## Summary
        The team reviewed the demo of the new search feature. Search works by subject and participant, across all recordings. The feature goes live on Friday.

        ## Decisions
        - The search feature is rolled out on Friday.

        ## Action items
        - **Mark**: write release notes (Thursday)

        ## Open questions
        - Will the PDF export make it into this sprint?
        """

    static let summary = """
        ## Samenvatting
        Het team bekeek de demo van de nieuwe zoekfunctie. Zoeken werkt op onderwerp en deelnemer, over alle opnames. De functie gaat vrijdag live.

        ## Besluiten
        - De zoekfunctie wordt vrijdag uitgerold.

        ## Actiepunten
        - **Mark**: release notes schrijven (donderdag)

        ## Open vragen
        - Komt de export naar PDF nog in deze sprint?
        """
}

/// Made-up meetings later today for the list on the left in the screenshots.
@MainActor
private var demoUpcoming: [CalendarMeeting] {
    let now = Date()
    let start = Calendar.current.date(byAdding: .hour, value: 1, to: now).map { Calendar.current.dateInterval(of: .hour, for: $0)?.start ?? $0 } ?? now
    return [
        CalendarMeeting(title: "Sprint planning", start: start, end: start.addingTimeInterval(45 * 60),
                        organizer: Participant(name: "Sanne de Boer", response: .accepted),
                        invitees: [Participant(name: "Mark Jansen", role: .required, response: .accepted),
                                   Participant(name: "Lotte Visser", role: .required, response: .noResponse),
                                   Participant(name: "Pieter Smit", role: .optional, response: .tentative)],
                        isTeamsMeeting: true, joinURL: URL(string: "https://teams.microsoft.com/l/meetup-join/demo"),
                        notes: "Agenda:\n1. Doelen van de sprint\n2. Inschatten van de stories\n\nBord: https://example.com/board"),
    ]
}
