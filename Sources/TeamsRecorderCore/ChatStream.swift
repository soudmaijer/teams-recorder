import Foundation

/// One event of a streamed OpenAI-compatible chat completion (server-sent events).
public enum ChatStreamEvent: Equatable, Sendable {
    /// llama-server only, with `return_progress`: how much of the prompt has been read.
    case promptProgress(processed: Int, total: Int)
    case content(String)
    case done
    case error(String)
    /// The model stopped at its output limit: the answer is not complete.
    case cutOff
}

public enum ChatStreamParser {
    /// The event in one line of the stream, or nil for lines without one (comments, keep-alives, empty deltas).
    public static func event(fromLine line: String) -> ChatStreamEvent? {
        guard line.hasPrefix("data:") else { return nil }
        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" { return .done }
        struct Chunk: Decodable {
            struct Progress: Decodable { let total: Int; let cache: Int?; let processed: Int }
            struct Choice: Decodable {
                struct Delta: Decodable { let content: String? }
                let delta: Delta?
                let finish_reason: String?
            }
            struct Failure: Decodable { let message: String? }
            let choices: [Choice]?
            let prompt_progress: Progress?
            let error: Failure?
        }
        guard let chunk = try? JSONDecoder().decode(Chunk.self, from: Data(payload.utf8)) else { return nil }
        if let error = chunk.error { return .error(error.message ?? "") }
        if let progress = chunk.prompt_progress {
            // Cached tokens were read before: they count as done.
            let cache = progress.cache ?? 0
            return .promptProgress(processed: progress.processed + cache, total: progress.total + cache)
        }
        if chunk.choices?.first?.finish_reason == "length" { return .cutOff }
        if let content = chunk.choices?.first?.delta?.content, !content.isEmpty { return .content(content) }
        return nil
    }
}

/// What a running summary is doing, shown below the model picker.
public struct SummaryProgress: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case starting
        case loadingModel(name: String, contextSize: Int)
        /// `fraction` is nil when the server does not report it (providers).
        case reading(fraction: Double?)
        case writing(words: Int)
        case combining
        /// The combined summary is checked for consistency.
        case reviewing
    }

    public var phase: Phase
    /// Set when the transcript is summarized in parts.
    public var part: (number: Int, count: Int)?
    public let startedAt: Date

    public init(phase: Phase = .starting, part: (number: Int, count: Int)? = nil, startedAt: Date = Date()) {
        self.phase = phase
        self.part = part
        self.startedAt = startedAt
    }

    public static func == (lhs: SummaryProgress, rhs: SummaryProgress) -> Bool {
        lhs.phase == rhs.phase && lhs.part?.number == rhs.part?.number && lhs.part?.count == rhs.part?.count
            && lhs.startedAt == rhs.startedAt
    }

    /// For a progress bar while the prompt is read.
    public var fraction: Double? {
        if case .reading(let fraction) = phase { return fraction }
        return nil
    }

    /// "Deel 2 van 3 · Transcript lezen… 45% · 1:12"
    public func text(at now: Date) -> String {
        var pieces: [String] = []
        if let part { pieces.append(String(localized: "Deel \(part.number) van \(part.count)")) }
        pieces.append(phaseText)
        pieces.append(Self.elapsed(now.timeIntervalSince(startedAt)))
        return pieces.joined(separator: " · ")
    }

    private var phaseText: String {
        switch phase {
        case .starting: String(localized: "Samenvatting voorbereiden…")
        case .loadingModel(let name, let contextSize):
            String(localized: "Model laden (\(name), \(contextSize / 1024)k context)…")
        case .reading(let fraction?): String(localized: "Transcript lezen… \(Int((fraction * 100).rounded()))%")
        case .reading(nil): String(localized: "Transcript lezen…")
        case .writing(let words): String(localized: "Samenvatting schrijven… \(words) woorden")
        case .combining: String(localized: "Delen samenvoegen…")
        case .reviewing: String(localized: "Samenvatting controleren…")
        }
    }

    static func elapsed(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    public static func wordCount(_ text: String) -> Int {
        text.split(whereSeparator: \.isWhitespace).count
    }
}
