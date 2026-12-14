import Foundation

/// The loudness of a track over time: log(1 + RMS) per 10 ms frame of 8 kHz mono audio.
/// Built in chunks, so an hour of audio never has to sit in memory as samples.
public struct AudioEnvelope: Equatable, Sendable {
    public static let sampleRate = 8000.0
    public static let frameDuration: TimeInterval = 0.01
    public static let samplesPerFrame = 80

    /// One value per frame.
    public private(set) var values: [Float] = []
    /// Samples of an unfinished frame, carried to the next chunk.
    private var pending: [Float] = []

    public init() {}

    /// An envelope from ready-made frame values, for tests and tools.
    public init(values: [Float]) {
        self.values = values
    }

    /// An envelope from all samples at once (8 kHz mono). A last partial frame is dropped.
    public init(samples: [Float]) {
        append(samples)
    }

    /// Adds the next chunk of 8 kHz mono samples.
    public mutating func append(_ samples: [Float]) {
        pending.append(contentsOf: samples)
        let frames = pending.count / Self.samplesPerFrame
        guard frames > 0 else { return }
        values.reserveCapacity(values.count + frames)
        for frame in 0..<frames {
            var sum: Float = 0
            for sample in pending[(frame * Self.samplesPerFrame)..<((frame + 1) * Self.samplesPerFrame)] {
                sum += sample * sample
            }
            values.append(log1p((sum / Float(Self.samplesPerFrame)).squareRoot()))
        }
        pending.removeFirst(frames * Self.samplesPerFrame)
    }

    public static func == (lhs: AudioEnvelope, rhs: AudioEnvelope) -> Bool {
        lhs.values == rhs.values
    }
}
