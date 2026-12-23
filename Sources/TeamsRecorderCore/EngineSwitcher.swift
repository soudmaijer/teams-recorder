import Foundation

/// Something that records from one device until it is stopped. It is never started twice.
public protocol RecordingEngine: AnyObject {
    var isRunning: Bool { get }
    /// `source` identifies the audio of this engine, see `SourceHandover`.
    func start(source: Int) throws
    func stop()
}

/// Decides which microphone engine runs: the one place where engines are made, replaced and thrown away.
///
/// The first start, another device, an engine that stopped by itself and a start without echo cancellation
/// all go through `start()`. Not safe for use from several threads: call it on one queue.
public final class EngineSwitcher<Engine: RecordingEngine> {
    private let wantsEchoCancellation: () -> Bool
    private let makeEngine: (_ echoCancellation: Bool) -> Engine
    public private(set) var current: Engine?
    private var currentCancelsEcho = false
    /// Whether the current engine delivered audio. macOS can start one that never does.
    private var currentDelivered = false
    /// The source number of the newest engine; 0 before the first.
    public private(set) var source = 0
    /// Engines that keep recording until the new one delivers audio, so a switch leaves no gap.
    public private(set) var outgoing: [Engine] = []
    /// Stopped engines. macOS can still send them a notice, and releasing them at once crashed the app.
    private var retired: [Engine] = []

    public init(wantsEchoCancellation: @escaping () -> Bool, makeEngine: @escaping (_ echoCancellation: Bool) -> Engine) {
        self.wantsEchoCancellation = wantsEchoCancellation
        self.makeEngine = makeEngine
    }

    /// Starts a new engine and lets it take over. Echo cancellation never costs the recording: when the engine
    /// does not start with it, another one starts without. When that fails too, the old engine, if any, goes on.
    ///
    /// `afterSilence`: no audio came for too long. An engine with echo cancellation that never delivered any then
    /// counts as one that did not start, and the next one goes without.
    public func start(afterSilence: Bool = false) throws {
        let echoCancellationIsSilent = afterSilence && current != nil && currentCancelsEcho && !currentDelivered
        if let current {
            if current.isRunning && currentDelivered { outgoing.append(current) } else { retire(current) }
            self.current = nil
        }
        if wantsEchoCancellation(), !echoCancellationIsSilent, (try? startEngine(echoCancellation: true)) != nil { return }
        try startEngine(echoCancellation: false)
    }

    private func startEngine(echoCancellation: Bool) throws {
        let engine = makeEngine(echoCancellation)
        source += 1
        do {
            try engine.start(source: source)
            current = engine
            currentCancelsEcho = echoCancellation
            currentDelivered = false
        } catch {
            retire(engine)
            throw error
        }
    }

    /// Call when an engine delivered its first audio: the ones before it can stop.
    public func delivered(source: Int) {
        guard source == self.source, current != nil else { return }
        currentDelivered = true
        stopOutgoing()
    }

    private func stopOutgoing() {
        outgoing.forEach(retire)
        outgoing = []
    }

    /// Stops everything. Keep the returned engines for a while before releasing them.
    public func stop() -> [Engine] {
        stopOutgoing()
        if let current { retire(current) }
        current = nil
        defer { retired = [] }
        return retired
    }

    private func retire(_ engine: Engine) {
        engine.stop()
        retired.append(engine)
    }
}
