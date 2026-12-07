import Foundation

/// The names shown instead of "Ik" and "Anderen", when they are known.
public struct SpeakerNames: Equatable, Sendable {
    public var me: String?
    public var others: String?

    public init(me: String? = nil, others: String? = nil) {
        self.me = me
        self.others = others
    }

    public func label(for speaker: Speaker) -> String {
        let name = speaker == .me ? me : others
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return speaker.label }
        return name
    }

    /// Your name, and the other person's when there is exactly one: the name set for this meeting, else the
    /// only invitee besides you, else the title of an ad-hoc call without invitees (Teams names a 1:1 call after the other person).
    public static func forMeeting(_ metadata: RecordingMetadata, myName: String?) -> SpeakerNames {
        SpeakerNames(me: myName, others: metadata.othersName ?? suggestedOthersName(metadata, myName: myName))
    }

    static func suggestedOthersName(_ metadata: RecordingMetadata, myName: String?) -> String? {
        let others = metadata.participants.filter { $0.name.caseInsensitiveCompare(myName ?? "") != .orderedSame }
        if others.count == 1 { return others[0].name }
        if others.isEmpty && metadata.isAdHoc { return metadata.title }
        return nil
    }
}
