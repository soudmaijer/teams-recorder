import Foundation

extension Transcript {
    /// The transcript for a model: consecutive segments of one speaker merged into blocks of at most
    /// `maxBlockDuration` seconds, one timestamp per block, no Markdown. About a third shorter than `markdown`.
    public func compactLines(names: SpeakerNames = SpeakerNames(), maxBlockDuration: TimeInterval = 120) -> [String] {
        var blocks: [(start: TimeInterval, label: String, texts: [String])] = []
        for segment in segments {
            let label = names.label(for: segment)
            if let last = blocks.last, last.label == label, segment.start - last.start < maxBlockDuration {
                blocks[blocks.count - 1].texts.append(segment.text)
            } else {
                blocks.append((segment.start, label, [segment.text]))
            }
        }
        return blocks.map { "[\(Self.timestamp($0.start))] \($0.label): \($0.texts.joined(separator: " "))" }
    }
}

/// How a summary fits in the context window of a model.
public enum SummaryPlan: Equatable, Sendable {
    /// The whole transcript in one request, with this context size.
    case whole(contextSize: Int)
    /// The transcript in parts of at most `partTokens`, summarized one by one and then combined.
    case inParts(contextSize: Int, partTokens: Int)
}

public enum ContextPlanner {
    /// The context llama-server gets when the transcript fits: little memory, fast to start.
    public static let defaultContextSize = 32_768
    /// Room for the instructions, the meeting details and the answer.
    static let reservedTokens = 6_000
    /// Tokens per character is about 1 / 2.7 for Dutch transcripts (measured); 2.5 keeps a margin.
    static let charactersPerToken = 2.5

    public static func estimatedTokens(_ text: String) -> Int {
        Int((Double(text.count) / charactersPerToken).rounded(.up))
    }

    /// The largest context this Mac can give a local model without swapping. Measured with a q8_0 cache:
    /// 128k costs about 2.6 GB on top of the model, 64k about 1.5 GB.
    public static func maximumContextSize(on hardware: MacHardware) -> Int {
        switch hardware.memoryGB {
        case 32...: 131_072
        case 24...: 65_536
        default: defaultContextSize
        }
    }

    /// From this length a local model reads the meeting in parts of about half an hour: a small model
    /// that reads two hours at once leaves out most of what was said (measured: 342 words for 140 minutes).
    public static let partsFromMinutes = 45.0
    static let minutesPerPart = 30.0

    /// Long meetings in parts of half an hour. Otherwise the default context when it fits,
    /// else a larger one when this Mac can take it, else in parts that fill the largest context.
    /// `readsLongMeetingsWhole`: a model that keeps details over a long text skips the half-hour parts.
    public static func localPlan(transcriptTokens: Int, meetingMinutes: Double, hardware: MacHardware,
                                 readsLongMeetingsWhole: Bool = false) -> SummaryPlan {
        if meetingMinutes >= partsFromMinutes && !readsLongMeetingsWhole {
            let partCount = (meetingMinutes / minutesPerPart).rounded(.up)
            let partTokens = min(Int((Double(transcriptTokens) / partCount).rounded(.up)) + 500, defaultContextSize - reservedTokens)
            return .inParts(contextSize: defaultContextSize, partTokens: partTokens)
        }
        let needed = transcriptTokens + reservedTokens
        let maximum = maximumContextSize(on: hardware)
        for size in [defaultContextSize, 65_536, 131_072] where size <= maximum && needed <= size {
            return .whole(contextSize: size)
        }
        return .inParts(contextSize: maximum, partTokens: maximum - reservedTokens)
    }

    /// For a provider whose context is unknown, after it refused the whole transcript.
    /// 24k tokens fits every model that is useful for summaries.
    public static let providerPartTokens = 24_000
}

public enum TranscriptParts {
    /// Groups lines into parts of at most `maxTokens`, never splitting a line. A line longer than that is a part on its own.
    public static func split(_ lines: [String], maxTokens: Int) -> [String] {
        var parts: [String] = []
        var current: [String] = []
        var tokens = 0
        for line in lines {
            let lineTokens = ContextPlanner.estimatedTokens(line) + 1
            if !current.isEmpty && tokens + lineTokens > maxTokens {
                parts.append(current.joined(separator: "\n"))
                current = []
                tokens = 0
            }
            current.append(line)
            tokens += lineTokens
        }
        if !current.isEmpty { parts.append(current.joined(separator: "\n")) }
        return parts
    }
}

/// A failed chat request, turned into a sentence for the user. The raw response goes to the log.
public enum ChatRequestError: LocalizedError, Equatable {
    case contextTooLong
    case unauthorized
    case rateLimited
    case modelNotFound
    case serverError
    case failed(status: Int)

    public init(status: Int, body: String) {
        let lower = body.lowercased()
        if lower.contains("exceed_context_size") || lower.contains("context_length_exceeded") || lower.contains("prompt is too long")
            || (lower.contains("context") && (lower.contains("exceed") || lower.contains("too long") || lower.contains("maximum"))) {
            self = .contextTooLong
            return
        }
        switch status {
        case 401, 403: self = .unauthorized
        case 404: self = .modelNotFound
        case 429: self = .rateLimited
        case 500...: self = .serverError
        default: self = .failed(status: status)
        }
    }

    public var errorDescription: String? {
        switch self {
        case .contextTooLong: String(localized: "Het transcript is te lang voor dit model.")
        case .unauthorized: String(localized: "De API-sleutel is ongeldig of heeft geen toegang. Controleer hem in Instellingen → Providers.")
        case .rateLimited: String(localized: "De provider krijgt te veel verzoeken. Probeer het over een paar minuten opnieuw.")
        case .modelNotFound: String(localized: "De provider kent dit model niet. Controleer de model-ID.")
        case .serverError: String(localized: "De provider heeft een storing. Probeer het later opnieuw.")
        case .failed(let status): String(localized: "Samenvatten mislukt (fout \(status)).")
        }
    }
}
