import Foundation

/// A last pass over a summary made from parts: each part was written on its own, so names, roles and
/// topics can disagree. Only the summary, the people of the parts and the focus go in, not the transcript.
public enum SummaryReview {
    /// A reviewed version with fewer words than this share of the original lost content: the original stays.
    public static let minimumWordShare = 0.8

    public static func messages(summary: String, context: PartContext, language: String) -> [ChatMessage] {
        var system = """
            You check a meeting summary that was written from notes on separate parts of the meeting. \
            Return the whole summary, corrected, in the same Markdown structure and headings. Fix only these:
            - Make names and roles consistent with the list of people below; one person keeps one name and one role.
            - Remove contradictions and merge topics that appear twice.
            Keep every other detail, bullet and time stamp. Do not shorten, do not add anything that is not in the summary. \
            Return only the summary, without comments about what you changed.
            """
        system += "\n\n" + SummaryLanguage.sentence(for: language)
        system = SummaryFocus.instructions(system, focus: context.focus)
            .replacingOccurrences(of: "Give that the most room. Add a heading of its own for it when the headings above do not fit it.",
                                  with: "Make sure the summary covers it, using only what the summary already says.")
        var user = ""
        if !context.people.isEmpty {
            user += "People in the meeting:\n" + context.people.map { "- " + $0 }.joined(separator: "\n") + "\n\n"
        }
        user += "Summary to check:\n\n" + summary
        return [ChatMessage(role: "system", content: system), ChatMessage(role: "user", content: user)]
    }

    /// The reviewed summary, unless it is empty or lost too many words: then the original.
    public static func accepted(original: String, reviewed: String) -> String {
        let reviewedWords = SummaryProgress.wordCount(reviewed)
        let originalWords = SummaryProgress.wordCount(original)
        guard reviewedWords > 0, Double(reviewedWords) >= Double(originalWords) * minimumWordShare else { return original }
        return reviewed
    }
}
