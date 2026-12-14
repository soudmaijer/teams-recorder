import Foundation

/// What a running transcription is doing, shown below the model picker.
public struct TranscriptionProgress: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case queued
        case preparing
        /// whisper listens to a part of the track to tell which language is spoken.
        case detectingLanguage
        /// `fraction` of the current track, nil when the engine does not report it.
        case transcribing(fraction: Double?)
        case recognizingSpeakers
    }

    public var phase: Phase
    /// The track being transcribed: the other participants, then you.
    public var speaker: Speaker?
    public let startedAt: Date

    public init(phase: Phase = .queued, speaker: Speaker? = nil, startedAt: Date = Date()) {
        self.phase = phase
        self.speaker = speaker
        self.startedAt = startedAt
    }

    /// Over both tracks: the other participants are the first half, you the second.
    public var fraction: Double? {
        guard case .transcribing(let fraction?) = phase, let speaker else { return nil }
        return (speaker == .others ? 0 : 0.5) + min(max(fraction, 0), 1) / 2
    }

    /// "Anderen (1 van 2) · Transcriberen… 45% · 1:12", the percentage over both tracks.
    public func text(at now: Date) -> String {
        var pieces: [String] = []
        if let speaker {
            let number = speaker == .others ? 1 : 2
            pieces.append(String(localized: "\(speaker.label) (\(number) van 2)"))
        }
        switch phase {
        case .queued: pieces.append(String(localized: "In de wachtrij"))
        case .preparing: pieces.append(String(localized: "Audio voorbereiden…"))
        case .detectingLanguage: pieces.append(String(localized: "Taal herkennen…"))
        // The total over both tracks, like the progress bar: not the current track alone.
        case .transcribing(let trackFraction?): pieces.append(String(localized: "Transcriberen… \(Int(((fraction ?? trackFraction) * 100).rounded()))%"))
        case .transcribing(nil): pieces.append(String(localized: "Transcriberen…"))
        case .recognizingSpeakers: pieces.append(String(localized: "Sprekers herkennen…"))
        }
        if phase != .queued { pieces.append(SummaryProgress.elapsed(now.timeIntervalSince(startedAt))) }
        return pieces.joined(separator: " · ")
    }
}

public enum WhisperProgress {
    /// whisper-cli with `-pp` writes lines such as "whisper_print_progress_callback: progress =  45%" to stderr.
    public static func fraction(fromLine line: String) -> Double? {
        guard let range = line.range(of: "progress ="),
              let percent = Int(line[range.upperBound...].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "%")))
        else { return nil }
        return Double(percent) / 100
    }

    /// whisper-cli writes "main: processing '<file>' (…)" to stderr when it starts each file.
    public static func startsFile(line: String) -> Bool {
        line.hasPrefix("main: processing '")
    }
}
