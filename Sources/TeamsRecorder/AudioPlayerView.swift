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
@MainActor
final class AudioPlayer: ObservableObject {
    @Published private(set) var isPlaying = false
    @Published private(set) var isLoaded = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var track: AudioPlayerView.Track = .both

    private var players: [AVAudioPlayer] = []
    private var spaceMonitor: Any?

    func watchSpaceBar(_ makeMonitor: () -> Any?) {
        guard spaceMonitor == nil else { return }
        spaceMonitor = makeMonitor()
    }

    func stopWatchingSpaceBar() {
        if let spaceMonitor { NSEvent.removeMonitor(spaceMonitor) }
        spaceMonitor = nil
    }
    private var timer: Timer?

    func load(_ urls: [URL]) {
        stop()
        players = urls.compactMap { try? AVAudioPlayer(contentsOf: $0) }
        players.forEach { $0.prepareToPlay() }
        isLoaded = !players.isEmpty
        duration = players.map(\.duration).max() ?? 0
        currentTime = 0
    }

    func togglePlayback() {
        guard let first = players.first else { return }
        if first.isPlaying {
            players.forEach { $0.pause() }
            timer?.invalidate()
            isPlaying = false
        } else {
            // Start all players at the same device time, so the tracks stay aligned.
            let startTime = first.deviceCurrentTime + 0.05
            players.forEach { $0.play(atTime: startTime) }
            timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.tick() }
            }
            isPlaying = true
        }
    }

    func seek(to time: TimeInterval) {
        let wasPlaying = isPlaying
        if wasPlaying { togglePlayback() }
        players.forEach { $0.currentTime = min(time, $0.duration) }
        currentTime = time
        if wasPlaying { togglePlayback() }
    }

    func stop() {
        players.forEach { $0.stop() }
        timer?.invalidate()
        isPlaying = false
    }

    private func tick() {
        currentTime = players.map(\.currentTime).max() ?? 0
        if !players.contains(where: \.isPlaying) { stop() }
    }
}
