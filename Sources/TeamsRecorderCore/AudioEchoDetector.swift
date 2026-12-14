import Foundation

/// Finds your lines that are the others' voice from the speakers, by comparing the loudness of the
/// microphone with the loudness of the Teams track a little earlier. Text matching (`EchoFilter`)
/// misses most echoes, because the transcriber hears the echo differently.
///
/// Your line is an echo when the microphone follows the Teams track closely (correlation at least
/// `strongCorrelation`), or somewhat (at least `weakCorrelation`) and its words also appear in a line
/// of the others close in time. Measured on two meetings, one over speakers and one with a headset.
public enum AudioEchoDetector {
    /// Own speech almost always stays below 0.3; echo is mostly 0.7 or more.
    public static let strongCorrelation = 0.7
    /// With latency (Bluetooth) echo often lands between 0.3 and 0.7, with matching text.
    public static let weakCorrelation = 0.3
    /// The share of your words (longer than 2 characters) that must appear in one line of the others.
    public static let minimumWordOverlap = 0.5
    /// How far apart the starts of your line and theirs may be for the word check.
    public static let maxStartDistance: TimeInterval = 15
    /// Shorter lines are not checked: too few frames for a reliable correlation.
    public static let minimumDuration: TimeInterval = 0.5
    /// How much later the microphone may hear the Teams audio.
    public static let maxLag: TimeInterval = 2.0
    public static let lagStep: TimeInterval = 0.02
    /// Only the first part of a long line is compared, to keep the lag search fast.
    public static let maxWindow: TimeInterval = 30
    /// An envelope with less spread than this in the window is flat (silence, muted), and is not compared.
    static let flatDeviation: Float = 1e-3

    /// Your lines without the ones that are echo. Lines of the others and short lines stay.
    public static func withoutEcho(_ segments: [TranscriptSegment], microphone: AudioEnvelope, teams: AudioEnvelope) -> [TranscriptSegment] {
        let others = segments.filter { $0.speaker == .others }
        return segments.filter { !isEcho($0, others: others, microphone: microphone, teams: teams) }
    }

    static func isEcho(_ segment: TranscriptSegment, others: [TranscriptSegment], microphone: AudioEnvelope, teams: AudioEnvelope) -> Bool {
        guard segment.speaker == .me,
              let correlation = correlation(of: segment, microphone: microphone, teams: teams) else { return false }
        if correlation >= strongCorrelation { return true }
        return correlation >= weakCorrelation && wordOverlap(of: segment, with: others) >= minimumWordOverlap
    }

    /// The highest correlation between the microphone during the line and the Teams track up to
    /// `maxLag` earlier. Nil when the line is short, outside the audio, or either envelope is flat.
    public static func correlation(of segment: TranscriptSegment, microphone: AudioEnvelope, teams: AudioEnvelope) -> Double? {
        guard segment.end - segment.start >= minimumDuration else { return nil }
        let frame = AudioEnvelope.frameDuration
        let start = Int((segment.start / frame).rounded())
        let end = min(Int((min(segment.end, segment.start + maxWindow) / frame).rounded()), microphone.values.count)
        let length = end - start
        guard start >= 0, length >= Int(minimumDuration / frame) else { return nil }
        let mic = Array(microphone.values[start..<end])
        guard deviation(mic) >= flatDeviation else { return nil }

        let step = max(1, Int((lagStep / frame).rounded()))
        var best: Double?
        for lag in stride(from: 0, to: Int((maxLag / frame).rounded()), by: step) {
            let from = start - lag
            guard from >= 0, from + length <= teams.values.count else { continue }
            let other = teams.values[from..<(from + length)]
            guard let value = pearson(mic, other) else { continue }
            best = max(best ?? value, value)
        }
        return best
    }

    /// The largest share of your words that appear in one line of the others starting close by.
    static func wordOverlap(of segment: TranscriptSegment, with others: [TranscriptSegment]) -> Double {
        let mine = words(segment.text)
        guard !mine.isEmpty else { return 0 }
        return others
            .filter { abs($0.start - segment.start) <= maxStartDistance }
            .map { Double(mine.intersection(words($0.text)).count) / Double(mine.count) }
            .max() ?? 0
    }

    static func words(_ text: String) -> Set<String> {
        Set(EchoFilter.words(text).filter { $0.count > 2 })
    }

    static func deviation<C: Collection>(_ values: C) -> Float where C.Element == Float {
        let mean = values.reduce(0, +) / Float(values.count)
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Float(values.count)
        return variance.squareRoot()
    }

    /// Pearson correlation; nil when `b` is flat.
    static func pearson(_ a: [Float], _ b: ArraySlice<Float>) -> Double? {
        let n = Double(a.count)
        var sumA = 0.0, sumB = 0.0
        for (x, y) in zip(a, b) { sumA += Double(x); sumB += Double(y) }
        let meanA = sumA / n, meanB = sumB / n
        var cov = 0.0, varA = 0.0, varB = 0.0
        for (x, y) in zip(a, b) {
            let dx = Double(x) - meanA, dy = Double(y) - meanB
            cov += dx * dy; varA += dx * dx; varB += dy * dy
        }
        let flat = Double(flatDeviation) * Double(flatDeviation) * n
        guard varA >= flat, varB >= flat else { return nil }
        return cov / (varA * varB).squareRoot()
    }
}
