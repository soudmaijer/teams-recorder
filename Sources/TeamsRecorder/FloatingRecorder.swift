import AppKit
import Combine
import SwiftUI
import TeamsRecorderCore

/// A small panel above all windows while a call is recorded: which devices are recorded, and how loud.
/// It folds to a dot with two meters, and remembers where it was put.
@MainActor
final class FloatingRecorder {
    private let controller: RecordingController
    private let state = FloatingRecorderState()
    private var panel: NSPanel?
    private var recordingWatch: AnyCancellable?
    private var collapseWatch: AnyCancellable?

    init(controller: RecordingController) {
        self.controller = controller
        recordingWatch = controller.$activeRecording
            .map { $0 != nil }
            .removeDuplicates()
            .sink { [weak self] isRecording in
                if isRecording { self?.show() } else { self?.hide() }
            }
    }

    private func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        panel.orderFrontRegardless()
    }

    private func hide() {
        panel?.orderOut(nil)
    }

    private func makePanel() -> NSPanel {
        let view = FloatingRecorderView(controller: controller, channels: controller.channels, state: state)
        let (panel, watch) = Self.makePanel(view: view, state: state, autosaveName: "FloatingRecorderPosition")
        collapseWatch = watch
        return panel
    }

    /// Builds the panel; `FloatingRecorderCheck` uses this too, so the check opens the same window as the app.
    static func makePanel(view: FloatingRecorderView, state: FloatingRecorderState, autosaveName: String?) -> (NSPanel, AnyCancellable) {
        let panel = NSPanel(contentRect: .zero, styleMask: [.nonactivatingPanel, .fullSizeContentView, .borderless], backing: .buffered, defer: true)
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        // The panel is sized by hand. Letting the hosting view resize the window on every
        // layout pass (sizingOptions) recursed until the stack ran out (crash in 0.9.11).
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        panel.contentView = host
        // With sizingOptions empty, host.fittingSize is zero: measure the view separately.
        let measure = { NSHostingController(rootView: view).sizeThatFits(in: NSSize(width: 1_000, height: 1_000)) }
        panel.setContentSize(measure())
        // Top right of the screen until it is moved; then where it was left.
        if !(autosaveName.map { panel.setFrameUsingName($0) } ?? false), let screen = NSScreen.main {
            panel.setFrameTopLeftPoint(NSPoint(x: screen.visibleFrame.maxX - 300, y: screen.visibleFrame.maxY - 12))
        }
        if let autosaveName { panel.setFrameAutosaveName(autosaveName) }
        let watch = state.$isCollapsed
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak panel] _ in
                guard let panel else { return }
                fit(panel, to: measure())
            }
        return (panel, watch)
    }

    /// Resizes while keeping the top left corner in place, so the panel folds towards its corner.
    private static func fit(_ panel: NSPanel, to size: NSSize) {
        let topLeft = NSPoint(x: panel.frame.minX, y: panel.frame.maxY)
        panel.setContentSize(size)
        panel.setFrameTopLeftPoint(topLeft)
    }
}

/// View state lives in an ObservableObject: the Command Line Tools lack the SwiftUI macro plugin that `@State` needs.
final class FloatingRecorderState: ObservableObject {
    private let persistent: Bool
    @Published var isCollapsed: Bool {
        didSet { if persistent { UserDefaults.standard.set(isCollapsed, forKey: "floatingRecorderCollapsed") } }
    }

    init(persistent: Bool = true) {
        self.persistent = persistent
        isCollapsed = persistent && UserDefaults.standard.bool(forKey: "floatingRecorderCollapsed")
    }
}

struct FloatingRecorderView: View {
    @ObservedObject var controller: RecordingController
    @ObservedObject var channels: LiveChannels
    @ObservedObject var state: FloatingRecorderState
    /// Start of the recording for the clock; the check and the screenshots set it, the app reads the controller.
    var demoStartedAt: Date?

    private var startedAt: Date? { demoStartedAt ?? controller.activeRecording?.metadata.startedAt }

    var body: some View {
        Group {
            if state.isCollapsed { collapsed } else { expanded }
        }
        .padding(10)
        // The window colour of the chosen theme, not a see-through material that takes on what is behind it.
        .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color(nsColor: .separatorColor)))
        .fixedSize()
    }

    private var collapsed: some View {
        HStack(spacing: 6) {
            RecordingDot()
            MiniMeter(level: channels.teams.level)
            MiniMeter(level: channels.microphone.level, isMuted: channels.microphone.teamsMute == .muted)
        }
        .contentShape(Rectangle())
        .onTapGesture { state.isCollapsed = false }
        .help("Uitklappen")
    }

    private var expanded: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                RecordingDot()
                if let startedAt {
                    TimelineView(.periodic(from: startedAt, by: 1)) { context in
                        Text(RecordingClock.text(context.date.timeIntervalSince(startedAt)))
                            .monospacedDigit()
                    }
                }
                Spacer()
                Button("Stop") { controller.stopRecordingByHand() }
                    .controlSize(.small)
                Button { state.isCollapsed = true } label: { Image(systemName: "chevron.up") }
                    .buttonStyle(.borderless)
                    .help("Inklappen")
            }
            FloatingChannelRow(systemImage: "speaker.wave.2", state: channels.teams)
            FloatingChannelRow(systemImage: "mic", state: channels.microphone)
        }
        .frame(width: 260)
    }
}

private struct FloatingChannelRow: View {
    let systemImage: String
    let state: ChannelState

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.teamsMute == .muted ? "mic.slash" : systemImage)
                .foregroundStyle(state.teamsMute == .muted ? .orange : .secondary)
                .frame(width: 16)
            Text(state.deviceLabel)
                .font(.caption)
                .foregroundStyle(state.hasFailed ? .red : .primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 120, alignment: .leading)
            MiniMeter(level: state.level, isMuted: state.teamsMute == .muted)
                .frame(maxWidth: .infinity)
        }
    }
}

private struct RecordingDot: View {
    var body: some View {
        Circle().fill(.red).frame(width: 8, height: 8)
    }
}

private struct MiniMeter: View {
    let level: Float
    var isMuted = false

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule()
                    .fill(isMuted ? .orange : .green)
                    .frame(width: geometry.size.width * CGFloat(level))
                    .animation(.linear(duration: 0.1), value: level)
            }
        }
        .frame(minWidth: 24, idealWidth: 24, maxWidth: 120)
        .frame(height: 6)
    }
}
