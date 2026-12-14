import Foundation

/// The language a summary is written in. The default is the language detected in the transcript.
public enum SummaryLanguage {
    /// The choices in the summary dialog: the transcript's language, the app's language, or a fixed one.
    public enum Choice: String, CaseIterable, Sendable {
        case automatic, system, dutch, english

        /// The language code to write the summary in.
        public func resolve(tracks: [TrackTranscription]?, appLanguage: String) -> String {
            switch self {
            case .automatic: SummaryLanguage.detected(in: tracks, fallback: appLanguage)
            case .system: appLanguage
            case .dutch: AppLanguage.dutch
            case .english: AppLanguage.english
            }
        }
    }

    /// Detected languages the summary can follow. Others fall back to the app language.
    static let options = ["nl", "en", "de", "fr", "es"]

    /// The language most tracks were transcribed in, when it is one of the options; otherwise `fallback`.
    public static func detected(in tracks: [TrackTranscription]?, fallback: String) -> String {
        let languages = (tracks ?? []).map(\.language).filter(options.contains)
        let counts = Dictionary(languages.map { ($0, 1) }, uniquingKeysWith: +)
        // Ties go to the track listed first, which is the others: they usually set the language of a meeting.
        return languages.max { counts[$0]! < counts[$1]! || (counts[$0]! == counts[$1]! && languages.firstIndex(of: $0)! > languages.firstIndex(of: $1)!) } ?? fallback
    }

    /// The instructions for a summary in `language`: unedited defaults switch to the matching default
    /// (English for languages without their own), and the language sentence names the language.
    /// The prompt sentence that fixes the output language, in English so every model reads it the same way.
    public static func sentence(for language: String) -> String {
        "Write the whole summary, headings included, in \(name(of: language)). "
            + "Translate the headings given above into \(name(of: language)) as well; keep their order and Markdown level."
    }

    /// The language's English name, for prompts: "Dutch", "English".
    public static func name(of language: String) -> String {
        Locale(identifier: "en").localizedString(forLanguageCode: language) ?? language
    }

    public static func instructions(_ stored: String, language: String) -> String {
        let base = SummaryPrompt.resolved(stored)
        let sentence = sentence(for: language)
        let replaced = base
            .replacingOccurrences(of: "Schrijf in de taal van het transcript.", with: sentence)
            .replacingOccurrences(of: "Write in the language of the transcript.", with: sentence)
        return (replaced == base ? base + "\n\n" + sentence : replaced) + "\n\n" + onlyWhatWasSaid
    }

    /// Added to every summary and notes prompt, also to instructions you edited.
    public static let onlyWhatWasSaid = """
        Only write what was actually said in the transcript. Do not invent, assume or fill in anything: \
        no names, numbers, dates, decisions, action items, owners or deadlines that were not said. \
        If something is unclear or incomplete, leave it out instead of guessing.
        """

}
