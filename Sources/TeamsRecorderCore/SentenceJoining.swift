import Foundation

extension Transcript {
    /// The segments as they are shown and copied. Whisper sometimes cuts one sentence over two segments;
    /// those are joined back into one line. The stored transcript stays as the engine made it.
    public var readableSegments: [TranscriptSegment] { SentenceJoining.joined(EchoFilter.withoutEcho(SegmentTiming.corrected(segments))) }
}

/// Whisper sometimes starts a segment at a short noise long before the words: 20 words "from 0:31 to 12:35".
/// The end is right, so such a start is estimated back from the end, and the segments are put in order again.
public enum SegmentTiming {
    /// Normal speech is about 2.5 words a second.
    static let wordsPerSecond = 2.5

    public static func corrected(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        segments.map(corrected).enumerated()
            .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
            .map(\.element)
    }

    static func corrected(_ segment: TranscriptSegment) -> TranscriptSegment {
        let words = Double(segment.text.split(separator: " ").count)
        let spoken = max(words / wordsPerSecond, 1)
        // Three times slower than normal speech plus 5 s of pauses is still believable.
        guard segment.end - segment.start > 3 * spoken + 5 else { return segment }
        var fixed = segment
        fixed.start = segment.end - spoken
        return fixed
    }
}

public enum SentenceJoining {
    /// The longest silence inside one sentence.
    static let maxGap: TimeInterval = 1.5
    /// A transcript without punctuation would otherwise become one endless line.
    static let maxLength = 400

    /// Joins a segment with the next when the same speaker goes on within `maxGap` and the sentence has not ended.
    public static func joined(_ segments: [TranscriptSegment]) -> [TranscriptSegment] {
        var result: [TranscriptSegment] = []
        for segment in segments {
            if let last = result.last, continues(last, with: segment) {
                result[result.count - 1].text = last.text.trimmingCharacters(in: .whitespaces) + " " + segment.text.trimmingCharacters(in: .whitespaces)
                result[result.count - 1].end = max(last.end, segment.end)
            } else {
                result.append(segment)
            }
        }
        return result
    }

    static func continues(_ first: TranscriptSegment, with next: TranscriptSegment) -> Bool {
        let text = first.text.trimmingCharacters(in: .whitespaces)
        guard first.speaker == next.speaker, first.otherSpeaker == next.otherSpeaker,
              next.start - first.end < maxGap, let end = text.last,
              text.count + next.text.count < maxLength else { return false }
        return !".?!…".contains(end)
    }
}

/// Which color of the palette a speaker gets: nil for you, then one per other speaker.
public enum SpeakerPalette {
    public enum Choice: Equatable { case me, unknown, other(Int) }

    /// `numbered`: several other speakers were recognized, so a line without a number is unknown.
    public static func choice(for segment: TranscriptSegment, numbered: Bool) -> Choice {
        guard segment.speaker == .others else { return .me }
        guard let number = segment.otherSpeaker else { return numbered ? .unknown : .other(0) }
        return .other(number - 1)
    }
}
