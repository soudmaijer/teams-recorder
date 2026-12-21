import AppKit
import Combine
import SwiftUI
import TeamsRecorderCore

/// Opens the real floating recorder panel on screen with demo data, folds it in and out and
/// moves the meters, then exits 0. A layout loop or crash in the panel ends the process instead.
/// Run with `TeamsRecorder --check-floating`. No recording, no microphone, no permissions.
@MainActor
enum FloatingRecorderCheck {
    static func run() -> Never {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.accessory)
        NSApp.finishLaunching()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("TeamsRecorderCheck-\(UUID().uuidString)")
        let controller = RecordingController(store: RecordingStore(root: root), watchForCalls: false)
        let channels = LiveChannels()
        channels.teams = ChannelState(deviceName: nil, sampleRate: 48_000, level: 0.5)
        channels.microphone = ChannelState(deviceName: nil, sampleRate: 24_000, level: 0.2)
        let state = FloatingRecorderState(persistent: false)
        let view = FloatingRecorderView(controller: controller, channels: channels, state: state, demoStartedAt: Date().addingTimeInterval(-3_599))
        let (panel, watch) = FloatingRecorder.makePanel(view: view, state: state, autosaveName: nil)
        panel.orderFrontRegardless()

        var sizes: Set<String> = []
        // Like a real start: devices appear after a moment, and the meters update about 30 times a second.
        for step in 0..<300 {
            if step == 30 { channels.teams.deviceName = "MacBook Pro-luidsprekers" }
            if step == 45 { channels.microphone.deviceName = "AirPods Pro" }
            if step >= 150, step % 25 == 0 { state.isCollapsed.toggle() }
            channels.teams.level = Float(step % 10) / 10
            channels.microphone.level = Float((step + 3) % 10) / 10
            RunLoop.main.run(until: Date().addingTimeInterval(1.0 / 30))
            panel.displayIfNeeded()
            sizes.insert("\(Int(panel.frame.width))x\(Int(panel.frame.height))")
        }
        _ = watch
        panel.orderOut(nil)
        try? FileManager.default.removeItem(at: root)
        // Folded and unfolded must give two different sizes, or the resize does not work.
        guard sizes.count >= 2 else {
            print("Floating recorder check failed: the panel never changed size (\(sizes.sorted()))")
            exit(1)
        }
        print("Floating recorder check passed: sizes \(sizes.sorted().joined(separator: ", "))")
        exit(0)
    }
}
