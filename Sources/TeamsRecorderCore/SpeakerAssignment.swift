import Foundation

/// A stretch of audio that a diarizer gave to one speaker.
public struct SpeakerTurn: Equatable, Sendable {
    public let start: TimeInterval
    public let end: TimeInterval
    public let speaker: String

    public init(start: TimeInterval, end: TimeInterval, speaker: String) {
        self.start = start
        self.end = end
        self.speaker = speaker
    }
}

public enum SpeakerAssignment {
    /// Gives each segment of the other participants the speaker whose turns overlap it most.
    /// Speakers are numbered by when they first speak. With only one speaker, nothing changes:
    /// "Anderen" (or the other person's name) is clearer than "Spreker 1".
    public static func numbered(_ segments: [RawSegment], turns: [SpeakerTurn]) -> [Int?] {
        let speakers = segments.map { segment in bestSpeaker(for: segment, in: turns) }
        var numbers: [String: Int] = [:]
        for case let speaker? in speakers where numbers[speaker] == nil {
            numbers[speaker] = numbers.count + 1
        }
        guard numbers.count > 1 else { return Array(repeating: nil, count: segments.count) }
        return speakers.map { $0.flatMap { numbers[$0] } }
    }

    private static func bestSpeaker(for segment: RawSegment, in turns: [SpeakerTurn]) -> String? {
        var overlapBySpeaker: [String: TimeInterval] = [:]
        for turn in turns {
            let overlap = min(segment.end, turn.end) - max(segment.start, turn.start)
            if overlap > 0 { overlapBySpeaker[turn.speaker, default: 0] += overlap }
        }
        return overlapBySpeaker.max { $0.value < $1.value }?.key
    }
}
