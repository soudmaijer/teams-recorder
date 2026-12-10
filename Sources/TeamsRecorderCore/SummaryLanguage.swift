import Foundation

/// The language a summary is written in. The default is the language detected in the transcript.
public enum SummaryLanguage {
    public static let options = ["nl", "en", "de", "fr", "es"]

    /// The language most tracks were transcribed in, when it is one of the options; otherwise `fallback`.
    public static func detected(in tracks: [TrackTranscription]?, fallback: String) -> String {
        let languages = (tracks ?? []).map(\.language).filter(options.contains)
        let counts = Dictionary(languages.map { ($0, 1) }, uniquingKeysWith: +)
        // Ties go to the track listed first, which is the others: they usually set the language of a meeting.
        return languages.max { counts[$0]! < counts[$1]! || (counts[$0]! == counts[$1]! && languages.firstIndex(of: $0)! > languages.firstIndex(of: $1)!) } ?? fallback
    }

    /// The instructions for a summary in `language`: unedited defaults switch to the matching default
    /// (English for languages without their own), and the language sentence names the language.
    public static func instructions(_ stored: String, language: String) -> String {
        let base = SummaryPrompt.resolved(stored, for: language == AppLanguage.dutch ? AppLanguage.dutch : AppLanguage.english)
        let name = Locale(identifier: "en").localizedString(forLanguageCode: language) ?? language
        let sentence = "Write the whole summary, headings included, in \(name)."
        let replaced = base
            .replacingOccurrences(of: "Schrijf in de taal van het transcript.", with: sentence)
            .replacingOccurrences(of: "Write in the language of the transcript.", with: sentence)
        return replaced == base ? base + "\n\n" + sentence : replaced
    }

    public static func label(_ language: String, locale: Locale = .current) -> String {
        (locale.localizedString(forLanguageCode: language) ?? language).capitalized(with: locale)
    }
}
