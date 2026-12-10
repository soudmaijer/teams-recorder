import Foundation

/// Without a headset the microphone also records the others from the speakers. Their sentence then
/// shows twice: once as theirs, once as yours. Your copy is left out.
public enum EchoFilter {
    /// Your line must have this many words: "Ja." after someone else's "Ja." is an answer, not an echo.
    static let minimumWords = 3
    /// The part of your line that must appear word for word, in one piece, in their line.
    static let minimumShare = 0.75
    /// How far apart in time the two lines may be.
    static let maxDistance: TimeInterval = 2

    public static func withoutEcho(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        let others = segments.filter { $0.speaker == .others }
        return segments.filter { segment in
            segment.speaker != .me || !others.contains { isEcho(segment, of: $0) }
        }
    }

    static func isEcho(_ mine: TranscriptSegment, of theirs: TranscriptSegment) -> Bool {
        guard theirs.start <= mine.end + maxDistance, theirs.end >= mine.start - maxDistance else { return false }
        let myWords = words(mine.text), theirWords = words(theirs.text)
        guard myWords.count >= minimumWords else { return false }
        return Double(longestCommonRun(myWords, theirWords)) / Double(myWords.count) >= minimumShare
    }

    static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The longest run of words that appears in both, in the same order.
    static func longestCommonRun(_ a: [String], _ b: [String]) -> Int {
        var best = 0
        var previous = [Int](repeating: 0, count: b.count + 1)
        for i in 1...max(a.count, 1) where i <= a.count {
            var current = [Int](repeating: 0, count: b.count + 1)
            for j in 1...max(b.count, 1) where j <= b.count && a[i - 1] == b[j - 1] {
                current[j] = previous[j - 1] + 1
                best = max(best, current[j])
            }
            previous = current
        }
        return best
    }
}
