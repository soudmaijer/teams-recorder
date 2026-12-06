import Foundation

/// One token from Parakeet with its time in the audio. A token is a piece of a word;
/// a token that starts a word begins with "▁" (SentencePiece) or a space.
public struct TimedToken: Equatable, Sendable {
    public let text: String
    public let start: TimeInterval
    public let end: TimeInterval

    public init(text: String, start: TimeInterval, end: TimeInterval) {
        self.text = text
        self.start = start
        self.end = end
    }
}

/// Groups Parakeet tokens into sentence-sized segments, like the segments whisper returns.
public enum TokenSegmenter {
    /// A pause this long starts a new segment, even without a full stop.
    public static let pauseThreshold: TimeInterval = 1.0
    /// Speech without punctuation or pauses is cut after this long.
    public static let maximumLength: TimeInterval = 30

    public static func segments(from tokens: [TimedToken]) -> [RawSegment] {
        var segments: [RawSegment] = []
        var text = ""
        var start: TimeInterval?
        var end: TimeInterval = 0

        func close() {
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if let start, !trimmed.isEmpty {
                segments.append(RawSegment(start: start, end: end, text: trimmed))
            }
            text = ""
            start = nil
        }

        for token in tokens {
            if let segmentStart = start,
               token.start - end >= pauseThreshold || token.end - segmentStart > maximumLength {
                close()
            }
            if start == nil { start = token.start }
            text += token.text.replacingOccurrences(of: "▁", with: " ")
            end = token.end
            if let last = text.trimmingCharacters(in: .whitespaces).last, ".?!".contains(last) {
                close()
            }
        }
        close()
        return segments
    }
}

/// Which local transcription model suits this Mac. Parakeet runs on the Neural Engine of Apple Silicon:
/// faster than whisper and about as accurate in Dutch. On Intel only whisper.cpp works well.
public enum LocalTranscriptionAdvisor {
    public static let parakeetID = "parakeet-v3"

    public static func supportsParakeet(on hardware: MacHardware) -> Bool {
        hardware.isAppleSilicon
    }

    public static func recommendedModelID(on hardware: MacHardware) -> String {
        supportsParakeet(on: hardware) ? parakeetID : "large-v3-turbo"
    }
}
