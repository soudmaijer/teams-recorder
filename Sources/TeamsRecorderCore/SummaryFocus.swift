import Foundation

/// What you ask a summary to pay attention to, for example "feedback per student" for a training.
public enum SummaryFocus {
    /// The instructions with your focus added, or unchanged without one.
    public static func instructions(_ base: String, focus: String?) -> String {
        guard let focus = cleaned(focus) else { return base }
        return base + "\n\n" + """
            The person who asked for this summary wants it to focus on: \(focus)
            Give that the most room. Add a heading of its own for it when the headings above do not fit it.
            """
    }

    /// Nil for an empty focus.
    public static func cleaned(_ focus: String?) -> String? {
        let trimmed = focus?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }
}

/// What one part of a long meeting passes on to the next: the focus and the people found so far,
/// so names and roles stay the same across parts.
public struct PartContext: Equatable {
    public var focus: String?
    /// Lines like "John Doe: student, presented the microservices module".
    public var people: [String]

    public init(focus: String? = nil, people: [String] = []) {
        self.focus = SummaryFocus.cleaned(focus)
        self.people = people
    }

    /// The heading every part's notes start with; fixed and in English so it can be read back.
    public static let peopleHeading = "### People"

    /// The people listed under `peopleHeading` in the notes of a part.
    public static func people(inNotes notes: String) -> [String] {
        var found: [String] = []
        var inSection = false
        for line in notes.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#") {
                inSection = trimmed.lowercased() == peopleHeading.lowercased()
                continue
            }
            guard inSection, trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") else { continue }
            let person = String(trimmed.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if !person.isEmpty { found.append(person) }
        }
        return found
    }

    /// The context for the next part: people from the notes added, a later line replacing an earlier one of the same name.
    public func adding(notes: String) -> PartContext {
        var merged = people
        for person in Self.people(inNotes: notes) {
            let name = Self.name(of: person)
            if let index = merged.firstIndex(where: { Self.name(of: $0) == name }) {
                merged[index] = person
            } else {
                merged.append(person)
            }
        }
        return PartContext(focus: focus, people: merged)
    }

    static func name(of person: String) -> String {
        (person.split(separator: ":", maxSplits: 1).first.map(String.init) ?? person)
            .replacingOccurrences(of: "*", with: "")
            .trimmingCharacters(in: .whitespaces)
            .lowercased()
    }
}
