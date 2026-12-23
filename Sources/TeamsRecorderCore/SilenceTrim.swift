import Foundation

/// Finds the silence at the start and end of a meeting, so it can be cut from the audio.
///
/// The recording starts when the call starts, often before anyone speaks, and ends when the call
/// ends. Both tracks are cut by the same amount, so they stay in step for the transcript. Silence in
/// the middle of the meeting stays.
public enum SilenceTrim {
    /// Loudness above which a block counts as sound: well above the noise of a quiet room, well below speech.
    public static let soundThresholdDecibels: Float = -45
    /// Sound kept before the first and after the last sound, so a first word is not clipped.
    public static let marginSeconds: Double = 1
    /// Trims shorter than this are not worth rewriting the files.
    public static let minimumTrimSeconds: Double = 2

    /// The part of a track that has sound, from the loudness (RMS) of consecutive blocks.
    /// Nil when the whole track is silent.
    public static func soundSpan(blockLoudness: [Float], blockSeconds: Double) -> ClosedRange<Double>? {
        let threshold = pow(10, soundThresholdDecibels / 20)
        guard let first = blockLoudness.firstIndex(where: { $0 > threshold }),
              let last = blockLoudness.lastIndex(where: { $0 > threshold }) else { return nil }
        return Double(first) * blockSeconds...Double(last + 1) * blockSeconds
    }

    /// The part to keep of tracks with these sound spans, or nil to keep everything.
    /// - Parameters:
    ///   - spans: the sound span of each track; nil for a silent track.
    ///   - duration: the length of the longest track; a shorter track is cut at its own end.
    public static func keptRange(spans: [ClosedRange<Double>?], duration: Double) -> ClosedRange<Double>? {
        let sounding = spans.compactMap { $0 }
        // A meeting without any sound is kept whole: nothing to go by.
        guard let firstSound = sounding.map(\.lowerBound).min(),
              let lastSound = sounding.map(\.upperBound).max() else { return nil }
        let start = max(0, firstSound - marginSeconds)
        let end = min(duration, lastSound + marginSeconds)
        guard start < end, start + (duration - end) >= minimumTrimSeconds else { return nil }
        return start...end
    }
}
