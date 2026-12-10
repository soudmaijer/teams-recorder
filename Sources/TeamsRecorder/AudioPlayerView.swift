import AppKit
import AVFoundation
import SwiftUI
import TeamsRecorderCore

/// Plays the audio of a recording: the other participants, yourself, or both together.
struct AudioPlayerView: View {
    enum Track: String, CaseIterable, Identifiable {
        case both, others, me
        var id: String { rawValue }

        var label: String {
            switch self {
            case .both: String(localized: "Beide")
            case .others: String(localized: "Anderen")
            case .me: String(localized: "Ik")
            }
        }
    }

    let recording: Recording
    @StateObject private var player = AudioPlayer()

    /// One row: the track, play/pause, position and time. Sits in a bar under the meeting, in every tab.
    var body: some View {
        HStack(spacing: 12) {
            Picker("Spoor", selection: $player.track) {
                ForEach(Track.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .controlSize(.large)
            .fixedSize()

            if player.isLoaded {
                Button {
                    player.togglePlayback()
                } label: {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3)
                        .frame(width: 28, height: 22)
                }
                .controlSize(.large)
                .help(player.isPlaying ? String(localized: "Pauzeren (spatie)") : String(localized: "Afspelen (spatie)"))
                Slider(value: Binding(get: { player.currentTime }, set: { player.seek(to: $0) }), in: 0...max(player.duration, 1))
                Text("\(format(player.currentTime)) / \(format(player.duration))")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            } else {
                Text("Geen audio gevonden voor dit spoor.").foregroundStyle(.secondary)
                Spacer()
            }
        }
        .onAppear {
            load()
            watchSpaceBar()
        }
        .onChange(of: player.track) { load() }
        .onDisappear {
            player.stop()
            player.stopWatchingSpaceBar()
        }
    }

    /// The space bar plays and pauses, unless you are typing, for example a speaker name or a search.
    private func watchSpaceBar() {
        let player = self.player
        player.watchSpaceBar { NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let isPlainSpace = event.keyCode == 49 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty
            guard isPlainSpace, player.isLoaded, !(event.window?.firstResponder is NSText) else { return event }
            player.togglePlayback()
            return nil
        } }
    }

    private func load() {
        switch player.track {
        case .both: player.load([recording.teamsAudioFile, recording.microphoneAudioFile])
        case .others: player.load([recording.teamsAudioFile])
        case .me: player.load([recording.microphoneAudioFile])
        }
    }

    private func format(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.time(pattern: .minuteSecond))
    }
}

/// Plays one or more files in sync, so both tracks of a call can be heard together.
/// The recordings are raw AAC (ADTS) without a length in the file. AVAudioPlayer guesses that length from
/// the bit rate at the start, which can be off by a factor of three; AVAudioFile counts the real frames.
/// So playback runs on AVAudioEngine with exact frame positions.
@MainActor
final class AudioPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoaded = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var track: AudioPlayerView.Track = .both

    private let engine = AVAudioEngine()
    private var tracks: [(node: AVAudioPlayerNode, file: AVAudioFile)] = []
    /// The position where the current playback started; the nodes count from there.
    private var startOffset: TimeInterval = 0
    private var spaceMonitor: Any?
    private var timer: Timer?

    func watchSpaceBar(_ makeMonitor: () -> Any?) {
        guard spaceMonitor == nil else { return }
        spaceMonitor = makeMonitor()
    }

    func stopWatchingSpaceBar() {
        if let spaceMonitor { NSEvent.removeMonitor(spaceMonitor) }
        spaceMonitor = nil
    }

    func load(_ urls: [URL]) {
        stop()
        tracks.forEach { engine.detach($0.node) }
        tracks = urls.compactMap { url in
            guard let file = try? AVAudioFile(forReading: url), file.length > 0 else { return nil }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: file.processingFormat)
            return (node, file)
        }
        isLoaded = !tracks.isEmpty
        duration = tracks.map { Double($0.file.length) / $0.file.processingFormat.sampleRate }.max() ?? 0
        startOffset = 0
        currentTime = 0
    }

    func togglePlayback() {
        guard !tracks.isEmpty else { return }
        if isPlaying {
            startOffset = position()
            tracks.forEach { $0.node.stop() }
            timer?.invalidate()
            isPlaying = false
            return
        }
        if startOffset >= duration { startOffset = 0 }
        do {
            if !engine.isRunning { try engine.start() }
        } catch {
            return
        }
        for (node, file) in tracks {
            let rate = file.processingFormat.sampleRate
            let first = AVAudioFramePosition(startOffset * rate)
            guard first < file.length else { continue }
            node.scheduleSegment(file, startingFrame: first, frameCount: AVAudioFrameCount(file.length - first), at: nil)
        }
        // Start all nodes at the same host time, so the tracks stay aligned.
        let start = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: 0.05))
        tracks.forEach { $0.node.play(at: start) }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        isPlaying = true
    }

    func seek(to time: TimeInterval) {
        let wasPlaying = isPlaying
        if wasPlaying { togglePlayback() }
        startOffset = min(max(time, 0), duration)
        currentTime = startOffset
        if wasPlaying { togglePlayback() }
    }

    func stop() {
        tracks.forEach { $0.node.stop() }
        timer?.invalidate()
        isPlaying = false
    }

    /// Where playback is now: the start offset plus what the first node has played since.
    private func position() -> TimeInterval {
        guard isPlaying, let (node, file) = tracks.first, let nodeTime = node.lastRenderTime,
              let playerTime = node.playerTime(forNodeTime: nodeTime), playerTime.sampleTime > 0 else { return startOffset }
        return min(startOffset + Double(playerTime.sampleTime) / file.processingFormat.sampleRate, duration)
    }

    private func tick() {
        currentTime = position()
        if currentTime >= duration - 0.05 {
            stop()
            startOffset = duration
            currentTime = duration
        }
    }
}
