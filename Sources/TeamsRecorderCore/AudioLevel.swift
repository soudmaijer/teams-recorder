import Foundation

/// How loud a piece of audio is, for the level meter of a recording that is running.
public enum AudioLevel {
    /// Below this level the meter shows nothing.
    public static let silenceDecibels: Float = -60

    /// The loudness of the samples from 0 (silence) to 1 (full scale), on a decibel scale.
    public static func meter(_ samples: UnsafeBufferPointer<Float>) -> Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for sample in samples { sum += sample * sample }
        let rms = (sum / Float(samples.count)).squareRoot()
        guard rms > 0 else { return 0 }
        let decibels = 20 * log10(rms)
        return min(1, max(0, (decibels - silenceDecibels) / -silenceDecibels))
    }
}
