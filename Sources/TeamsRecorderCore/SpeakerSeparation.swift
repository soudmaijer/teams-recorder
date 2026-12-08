import Foundation

/// How easily two voices in the Teams track count as one speaker.
///
/// Speaker recognition compares a voice print of every stretch of speech and groups the ones that are
/// close. The threshold is the distance (0 to 2) under which two prints count as one person: higher
/// merges more and finds fewer speakers. One person who sounds different now and then (another
/// microphone, laughing) can come out as two speakers; a higher threshold joins them.
public enum SpeakerSeparation {
    /// The value of the speaker recognition models (pyannote).
    public static let defaultThreshold = 0.6
    /// The range offered in the app: outside it, everyone becomes one speaker or every sentence another.
    public static let range: ClosedRange<Double> = 0.3...1.0

    public static func clamped(_ threshold: Double) -> Double {
        min(max(threshold, range.lowerBound), range.upperBound)
    }
}
