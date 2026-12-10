import Foundation
import NaturalLanguage

extension Transcript {
    /// The language of each speaker's track: the one recorded per track, else the language chosen
    /// for the whole transcript, else (with "auto") what the text of that track is written in.
    public var languageTracks: [TrackTranscription] {
        [Speaker.others, .me].compactMap { speaker in
            let recorded = tracks?.first { $0.speaker == speaker }
            if let recorded, recorded.language != TranscriptionLanguage.automatic.rawValue { return recorded }
            guard segments.contains(where: { $0.speaker == speaker }) else { return nil }
            if language != TranscriptionLanguage.automatic.rawValue {
                return TrackTranscription(speaker: speaker, language: language, model: recorded?.model ?? "")
            }
            guard let code = Self.language(of: segments.filter { $0.speaker == speaker }.map(\.text)) else { return nil }
            return TrackTranscription(speaker: speaker, language: code, model: recorded?.model ?? "")
        }
    }

    /// The dominant language of some text, or nil when there are too few words to tell.
    static func language(of texts: [String]) -> String? {
        let text = texts.joined(separator: " ")
        guard text.split(separator: " ").count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(text)
        return recognizer.dominantLanguage?.rawValue
    }
}
