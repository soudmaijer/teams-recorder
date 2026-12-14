import Foundation

/// The text of a calendar invitation, without what Teams adds to every invitation.
public enum InvitationText {
    /// At most this much goes into a summary prompt.
    public static let promptLimit = 3_000

    /// The invitation text without the Teams join block, or nil when nothing else is left.
    /// Teams puts its block between two lines of underscores; without those, lines with a join link,
    /// meeting ID or passcode go.
    public static func cleaned(_ text: String?) -> String? {
        guard let text else { return nil }
        var kept: [String] = []
        var inTeamsBlock = false
        for line in text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if isRule(trimmed) {
                inTeamsBlock.toggle()
                continue
            }
            if inTeamsBlock || isTeamsLine(trimmed) { continue }
            kept.append(line.trimmingCharacters(in: .whitespaces))
        }
        // No more than one empty line in a row.
        var result: [String] = []
        for line in kept where !(line.isEmpty && (result.last?.isEmpty ?? true)) {
            result.append(line)
        }
        let joined = result.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    static func isRule(_ line: String) -> Bool {
        line.count >= 10 && line.allSatisfy { $0 == "_" || $0 == "-" || $0 == "=" }
    }

    static let teamsMarkers = [
        "teams.microsoft.com", "microsoft teams-vergadering", "microsoft teams meeting", "microsoft teams need help",
        "vergader-id", "meeting id:", "wachtwoord:", "passcode:", "deelnemen aan de vergadering", "join the meeting now",
        "join on your computer", "deelnemen op uw computer", "aka.ms/jointeamsmeeting", "meeting options", "vergaderopties",
        "download teams", "join with a video conferencing device", "hulp nodig?", "need help?",
    ]

    static func isTeamsLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        return teamsMarkers.contains { lower.contains($0) }
    }

    /// For a summary prompt: cut at `promptLimit` characters.
    public static func forPrompt(_ text: String) -> String {
        text.count <= promptLimit ? text : String(text.prefix(promptLimit)) + "…"
    }
}
