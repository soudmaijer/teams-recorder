import Foundation

/// Whether a recording is transcribed, and then summarized, without a click once it is saved. Both off by default.
public struct AutoProcessing {
    public static let transcribeKey = "autoTranscribe"
    public static let summarizeKey = "autoSummarize"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var transcribes: Bool {
        defaults.bool(forKey: Self.transcribeKey)
    }

    /// Only with automatic transcription: a summary needs a transcript.
    public var summarizes: Bool {
        transcribes && defaults.bool(forKey: Self.summarizeKey)
    }
}
