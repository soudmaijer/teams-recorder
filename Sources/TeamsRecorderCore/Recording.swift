import Foundation

public struct Participant: Codable, Equatable, Hashable {
    /// Whether the invitation asks the person to come. Nil for people not from a calendar.
    public enum Role: String, Codable, Sendable { case required, optional }
    /// The answer to the invitation.
    public enum Response: String, Codable, Sendable { case accepted, tentative, declined, noResponse = "none" }

    public var name: String
    public var email: String?
    public var role: Role?
    public var response: Response?

    public init(name: String, email: String? = nil, role: Role? = nil, response: Response? = nil) {
        self.name = name
        self.email = email
        self.role = role
        self.response = response
    }

    // The same person, whatever the role or answer: the organizer is found among the invitees by this.
    public static func == (lhs: Participant, rhs: Participant) -> Bool {
        lhs.name == rhs.name && lhs.email == rhs.email
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(name)
        hasher.combine(email)
    }
}

public struct RecordingMetadata: Codable, Equatable {
    public var startedAt: Date
    public var endedAt: Date?
    public var title: String?
    /// The Teams window title of an ad-hoc call, as captured while recording. Unlike `title`, renaming does not change it.
    public var callTitle: String?
    public var organizer: Participant?
    public var invitees: [Participant]
    /// True when no calendar meeting matched the call, for example a "Meet now" call.
    public var isAdHoc: Bool
    /// The name of the other person, set by hand for this meeting. Shown instead of "Anderen".
    public var othersName: String?
    /// Names given to recognized other participants, keyed by their number ("1", "2").
    public var speakerNames: [String: String]?
    /// The text of the calendar invitation, without the Teams join block: the agenda, as context.
    public var invitationText: String?

    public init(
        startedAt: Date,
        endedAt: Date? = nil,
        title: String? = nil,
        organizer: Participant? = nil,
        invitees: [Participant] = [],
        isAdHoc: Bool = false
    ) {
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.title = title
        self.organizer = organizer
        self.invitees = invitees
        self.isAdHoc = isAdHoc
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        startedAt = try container.decode(Date.self, forKey: .startedAt)
        endedAt = try container.decodeIfPresent(Date.self, forKey: .endedAt)
        let storedTitle = try container.decodeIfPresent(String.self, forKey: .title)
        organizer = try container.decodeIfPresent(Participant.self, forKey: .organizer)
        invitees = try container.decodeIfPresent([Participant].self, forKey: .invitees) ?? []
        isAdHoc = try container.decodeIfPresent(Bool.self, forKey: .isAdHoc) ?? false
        // Older versions stored a Teams screen such as "Deelnemen aan vergadering" as the title of an ad-hoc call.
        title = isAdHoc && storedTitle.map(TeamsWindowTitle.isGeneric) == true ? nil : storedTitle
        // Older versions kept only `title`; it was the captured window title unless renamed since.
        callTitle = try container.decodeIfPresent(String.self, forKey: .callTitle) ?? (isAdHoc ? title : nil)
        othersName = try container.decodeIfPresent(String.self, forKey: .othersName)
        speakerNames = try container.decodeIfPresent([String: String].self, forKey: .speakerNames)
        invitationText = try container.decodeIfPresent(String.self, forKey: .invitationText)
    }

    /// Sets the names of numbered speakers. An empty name goes back to the number; others stay.
    public mutating func setSpeakerNames(_ names: [Int: String]) {
        var stored = speakerNames ?? [:]
        for (number, name) in names {
            let trimmed = name.trimmingCharacters(in: .whitespaces)
            stored[String(number)] = trimmed.isEmpty ? nil : trimmed
        }
        speakerNames = stored.isEmpty ? nil : stored
    }

    public var duration: TimeInterval? {
        endedAt.map { $0.timeIntervalSince(startedAt) }
    }

    public var displayTitle: String {
        guard let title, !title.isEmpty else { return String(localized: "Teams-call") }
        return title
    }

    /// Organizer first, then the other invitees, without duplicates.
    public var participants: [Participant] {
        var seen = Set<String>()
        return ([organizer].compactMap { $0 } + invitees).filter { participant in
            seen.insert((participant.email ?? participant.name).lowercased()).inserted
        }
    }
}

public struct Recording: Identifiable, Equatable, Hashable {
    public let folder: URL
    public var metadata: RecordingMetadata

    public init(folder: URL, metadata: RecordingMetadata) {
        self.folder = folder
        self.metadata = metadata
    }

    public var id: String { folder.lastPathComponent }
    public var teamsAudioFile: URL { audioFile(named: RecordingFiles.teamsAudio) }
    public var microphoneAudioFile: URL { audioFile(named: RecordingFiles.microphoneAudio) }

    /// New recordings are ADTS AAC (.aac): every frame stands on its own, so the audio written
    /// before a crash stays playable. An .m4a only becomes readable once it is closed.
    /// Recordings from before that change keep their .m4a.
    private func audioFile(named name: String) -> URL {
        let legacy = folder.appendingPathComponent(name).deletingPathExtension().appendingPathExtension("m4a")
        if FileManager.default.fileExists(atPath: legacy.path) { return legacy }
        return folder.appendingPathComponent(name)
    }
    public var transcriptFile: URL { folder.appendingPathComponent(RecordingFiles.transcript) }
    public var transcriptMarkdownFile: URL { folder.appendingPathComponent(RecordingFiles.transcriptMarkdown) }
    /// The two audio tracks. Not needed any more once there is a transcript, apart from transcribing again.
    public var audioFiles: [URL] { [teamsAudioFile, microphoneAudioFile] }
    public var summaryFile: URL { folder.appendingPathComponent(RecordingFiles.summary) }
    public var summaryMarkdownFile: URL { folder.appendingPathComponent(RecordingFiles.summaryMarkdown) }

    public static func == (lhs: Recording, rhs: Recording) -> Bool {
        lhs.id == rhs.id && lhs.metadata == rhs.metadata
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

public enum RecordingFiles {
    public static let metadata = "meta.json"
    public static let teamsAudio = "teams.aac"
    public static let microphoneAudio = "microphone.aac"
    public static let transcript = "transcript.json"
    public static let transcriptMarkdown = "transcript.md"
    public static let summary = "summary.json"
    public static let summaryMarkdown = "summary.md"
}
