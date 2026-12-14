import Foundation

public enum Speaker: String, Codable {
    case me
    case others

    public var label: String {
        switch self {
        case .me: String(localized: "Ik")
        case .others: String(localized: "Anderen")
        }
    }
}

public struct TranscriptSegment: Codable, Equatable {
    public var speaker: Speaker
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String
    /// Which of the other participants spoke, from 1, when more than one was recognized.
    public var otherSpeaker: Int?

    public init(speaker: Speaker, start: TimeInterval, end: TimeInterval, text: String, otherSpeaker: Int? = nil) {
        self.speaker = speaker
        self.start = start
        self.end = end
        self.text = text
        self.otherSpeaker = otherSpeaker
    }
}

public struct Transcript: Codable, Equatable {
    public var segments: [TranscriptSegment]
    /// Human-readable description of what produced the transcript, for example "Lokaal: large-v3-turbo".
    public var engine: String
    public var language: String
    public var createdAt: Date
    /// Per track, the language and model, when the engine was chosen automatically. Nil in older transcripts.
    public var tracks: [TrackTranscription]?

    public init(segments: [TranscriptSegment], engine: String, language: String, createdAt: Date, tracks: [TrackTranscription]? = nil) {
        self.segments = segments
        self.engine = engine
        self.language = language
        self.createdAt = createdAt
        self.tracks = tracks
    }

    /// Plain-text version with timestamps and speaker labels, for reading and for summarizing.
    public var markdown: String { markdown(names: SpeakerNames()) }

    /// The numbers of the other participants that were recognized, in order: [] when they were not told apart.
    public var otherSpeakerNumbers: [Int] {
        Array(Set(segments.compactMap(\.otherSpeaker))).sorted()
    }

    public func markdown(names: SpeakerNames) -> String {
        readableSegments.map { "[\(Self.timestamp($0.start))] **\(names.label(for: $0)):** \($0.text)" }
            .joined(separator: "\n\n")
    }

    public static func timestamp(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let hours = total / 3600, minutes = (total % 3600) / 60, secs = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, secs)
            : String(format: "%02d:%02d", minutes, secs)
    }
}

/// Text without a speaker or position yet, as returned by a transcription engine.
public struct RawSegment: Equatable {
    public var start: TimeInterval
    public var end: TimeInterval
    public var text: String

    public init(start: TimeInterval, end: TimeInterval, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }

    public func shifted(by offset: TimeInterval) -> RawSegment {
        RawSegment(start: start + offset, end: end + offset, text: text)
    }
}

public enum TranscriptMerger {
    /// Combines the segments of both tracks into one conversation, ordered by start time.
    /// Empty segments, whisper's non-speech markers like "[BLANK_AUDIO]" and known hallucinations are dropped.
    /// Your segments that echo theirs (the microphone picked up the speakers) are dropped, see `EchoFilter`.
    /// `otherSpeakers` numbers the segments of `others` when several other participants were recognized.
    public static func merge(others: [RawSegment], me: [RawSegment], otherSpeakers: [Int?] = []) -> [TranscriptSegment] {
        let numbers = otherSpeakers.count == others.count ? otherSpeakers : Array(repeating: nil, count: others.count)
        let tagged = zip(others, numbers).map { ($0, Speaker.others, $1) } + me.map { ($0, Speaker.me, nil as Int?) }
        let merged = tagged
            .map { segment, speaker, number in
                TranscriptSegment(
                    speaker: speaker,
                    start: segment.start,
                    end: segment.end,
                    text: segment.text.trimmingCharacters(in: .whitespacesAndNewlines),
                    otherSpeaker: number
                )
            }
            .filter { !$0.text.isEmpty && !isNonSpeechMarker($0.text) && !isKnownHallucination($0.text) }
            .sorted { $0.start < $1.start }
        return EchoFilter.withoutEcho(merged)
    }

    /// Whisper learned these from subtitle credits and video endings, and writes them during silence.
    /// A segment is dropped when it contains a credit phrase, or when it is nothing but a closing phrase.
    static let hallucinatedCredits = ["castingwords", "amara.org", "ondertiteling door", "ondertitels ingediend door", "subtitles by"]
    static let hallucinatedClosings = [
        "thanks for watching", "thank you for watching", "please subscribe", "like and subscribe",
        "bedankt voor het kijken", "bedankt voor het luisteren", "tot de volgende keer",
    ]

    static func isKnownHallucination(_ text: String) -> Bool {
        let lowered = text.lowercased()
        if hallucinatedCredits.contains(where: lowered.contains) { return true }
        let bare = lowered.trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return hallucinatedClosings.contains(bare)
    }

    static func isNonSpeechMarker(_ text: String) -> Bool {
        // No letters or digits at all: whisper's "***", "...", "- -" and the like, written during silence.
        if !text.unicodeScalars.contains(where: CharacterSet.alphanumerics.contains) { return true }
        let bracketed = (text.hasPrefix("[") && text.hasSuffix("]")) || (text.hasPrefix("(") && text.hasSuffix(")"))
        return bracketed && !text.dropFirst().dropLast().contains(where: { $0 == "[" || $0 == "(" })
    }
}
