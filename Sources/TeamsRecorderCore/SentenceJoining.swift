import Foundation

extension Transcript {
    /// The segments as they are shown and copied. Whisper sometimes cuts one sentence over two segments;
    /// those are joined back into one line. The stored transcript stays as the engine made it.
    public var readableSegments: [TranscriptSegment] { SentenceJoining.joined(segments) }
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
    public static func index(for segment: TranscriptSegment) -> Int? {
        guard segment.speaker == .others else { return nil }
        // "Anderen" without numbers is speaker 1.
        return (segment.otherSpeaker ?? 1) - 1
    }
}
