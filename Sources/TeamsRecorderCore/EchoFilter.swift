import Foundation

/// Without a headset the microphone also records the others from the speakers. Their sentence then
/// shows twice: once as theirs, once as yours. Your copy is left out.
///
/// Your line counts as an echo of theirs when both are close in time and your text is near-identical
/// to theirs, or is a piece of their (longer) line.
public enum EchoFilter {
    /// Your normalised text must be this long: "Ja." after someone else's "Ja." is an answer, not an echo.
    static let minimumLength = 15
    /// How alike the two normalised texts must be, from 0 (nothing shared) to 1 (the same words in the same order).
    static let minimumSimilarity = 0.6
    /// Your line must have this many words to count as a piece of theirs.
    static let minimumWords = 3
    /// The part of your line that must appear word for word, in one piece, in their line.
    static let minimumShare = 0.75
    /// How far apart the starts of the two lines may be. Transcribers place the same sentence up to
    /// several seconds apart on the two tracks.
    static let maxStartDistance: TimeInterval = 8
    /// How far apart the two lines may be when yours falls inside a long line of theirs.
    static let maxGap: TimeInterval = 2

    public static func withoutEcho(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        let others = segments.filter { $0.speaker == .others }
        // Each of their lines is split into words once, and only when one of your lines is close enough to need it.
        var theirWords: [Int: [String]] = [:]
        return segments.filter { segment in
            guard segment.speaker == .me else { return true }
            let myWords = words(segment.text)
            // Too short to be an echo, whatever they said.
            guard myWords.joined(separator: " ").count >= minimumLength else { return true }
            return !others.indices.contains { index in
                guard isClose(segment, to: others[index]) else { return false }
                let cached = theirWords[index] ?? Self.words(others[index].text)
                theirWords[index] = cached
                return isEcho(segment, myWords: myWords, of: others[index], theirWords: cached)
            }
        }
    }

    /// Whether the two lines are near enough in time to be the same sentence.
    private static func isClose(_ mine: TranscriptSegment, to theirs: TranscriptSegment) -> Bool {
        startsClose(mine, theirs) || overlaps(mine, theirs)
    }

    private static func startsClose(_ mine: TranscriptSegment, _ theirs: TranscriptSegment) -> Bool {
        abs(theirs.start - mine.start) <= maxStartDistance
    }

    private static func overlaps(_ mine: TranscriptSegment, _ theirs: TranscriptSegment) -> Bool {
        theirs.start <= mine.end + maxGap && theirs.end >= mine.start - maxGap
    }

    /// The text comparison, for two lines that are close in time and your line long enough.
    private static func isEcho(_ mine: TranscriptSegment, myWords: [String], of theirs: TranscriptSegment, theirWords: [String]) -> Bool {
        if startsClose(mine, theirs) && similarity(myWords, theirWords) >= minimumSimilarity { return true }
        guard myWords.count >= minimumWords else { return false }
        return Double(longestCommonRun(myWords, theirWords)) / Double(myWords.count) >= minimumShare
    }

    /// Lowercase words without punctuation, so "Oké, dus." and "oké dus" are the same.
    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The share of words both have in the same order: 2 x common words / all words.
    static func similarity(_ a: [String], _ b: [String]) -> Double {
        guard !a.isEmpty || !b.isEmpty else { return 1 }
        return 2 * Double(longestCommonSubsequence(a, b)) / Double(a.count + b.count)
    }

    /// The most words that appear in both, in the same order, gaps allowed.
    static func longestCommonSubsequence(_ a: [String], _ b: [String]) -> Int {
        var previous = [Int](repeating: 0, count: b.count + 1)
        for word in a {
            var current = [Int](repeating: 0, count: b.count + 1)
            for (j, other) in b.enumerated() {
                current[j + 1] = word == other ? previous[j] + 1 : max(previous[j + 1], current[j])
            }
            previous = current
        }
        return previous[b.count]
    }

    /// The longest run of words that appears in both, in the same order.
    static func longestCommonRun(_ a: [String], _ b: [String]) -> Int {
        var best = 0
        var previous = [Int](repeating: 0, count: b.count + 1)
        for word in a {
            var current = [Int](repeating: 0, count: b.count + 1)
            for (j, other) in b.enumerated() where word == other {
                current[j + 1] = previous[j] + 1
                best = max(best, current[j + 1])
            }
            previous = current
        }
        return best
    }
}
