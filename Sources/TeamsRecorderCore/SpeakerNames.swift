import Foundation

/// The names shown instead of "Ik" and "Anderen", when they are known.
public struct SpeakerNames: Equatable, Sendable {
    public var me: String?
    public var others: String?
    /// Names of the recognized other participants, by number.
    public var numbered: [Int: String]
    /// Several other speakers were recognized. A line of the others without a number is then "Onbekend":
    /// speaker recognition skips short bits like "Ja.", and guessing who said them is often wrong.
    public var hasNumberedSpeakers: Bool

    public init(me: String? = nil, others: String? = nil, numbered: [Int: String] = [:], hasNumberedSpeakers: Bool = false) {
        self.me = me
        self.others = others
        self.numbered = numbered
        self.hasNumberedSpeakers = hasNumberedSpeakers
    }

    /// "Spreker 2" or the name given to that speaker, else the name of the speaker's side.
    public func label(for segment: TranscriptSegment) -> String {
        guard segment.speaker == .others else { return sideLabel(for: segment.speaker) }
        guard let number = segment.otherSpeaker else {
            return hasNumberedSpeakers ? String(localized: "Onbekend") : sideLabel(for: .others)
        }
        return label(forOther: number)
    }

    public func label(forOther number: Int) -> String {
        guard let name = numbered[number]?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
            return String(localized: "Spreker \(number)")
        }
        return name
    }

    public func sideLabel(for speaker: Speaker) -> String {
        let name = speaker == .me ? me : others
        guard let name = name?.trimmingCharacters(in: .whitespaces), !name.isEmpty else { return speaker.label }
        return name
    }

    /// Your name, and the other person's when there is exactly one: the name set for this meeting, else the
    /// only invitee besides you, else the Teams window title of an ad-hoc call without invitees (Teams names a 1:1 call
    /// after the other person). No name is suggested when the transcript recognized several other speakers:
    /// then "Anderen" is not one person.
    public static func forMeeting(_ metadata: RecordingMetadata, myName: String?, transcript: Transcript? = nil) -> SpeakerNames {
        let severalOthers = (transcript?.otherSpeakerNumbers.count ?? 0) > 1
        let suggestion = severalOthers ? nil : suggestedOthersName(metadata, myName: myName)
        let numbered = Dictionary(uniqueKeysWithValues: (metadata.speakerNames ?? [:]).compactMap { key, name in
            Int(key).map { ($0, name) }
        })
        return SpeakerNames(me: myName, others: metadata.othersName ?? suggestion, numbered: numbered, hasNumberedSpeakers: severalOthers)
    }

    /// Who was in the call as far as known without a transcript: you, and the other person when there is one.
    public var knownPeople: [String] {
        [me, others].compactMap { $0?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    static func suggestedOthersName(_ metadata: RecordingMetadata, myName: String?) -> String? {
        let others = metadata.participants.filter { $0.name.caseInsensitiveCompare(myName ?? "") != .orderedSame }
        if others.count == 1 { return others[0].name }
        return nil
    }
}

extension SpeakerNames {
    /// The names for the speakers of a new transcript of the same audio. Each transcription numbers the speakers
    /// again, so a name goes to the new speaker who talks most at the moments its old speaker did.
    /// A name without such a speaker is left out: no name is better than the wrong one.
    public static func carriedOver(_ names: [Int: String], from old: Transcript, to new: Transcript) -> [Int: String] {
        struct Match { let old: Int; let new: Int; let seconds: TimeInterval }
        var shared: [Int: [Int: TimeInterval]] = [:]
        let newSegments = new.segments.filter { $0.otherSpeaker != nil }
        for before in old.segments {
            guard let oldNumber = before.otherSpeaker, names[oldNumber] != nil else { continue }
            for after in newSegments {
                guard let newNumber = after.otherSpeaker else { continue }
                let seconds = min(before.end, after.end) - max(before.start, after.start)
                if seconds > 0 { shared[oldNumber, default: [:]][newNumber, default: 0] += seconds }
            }
        }
        let matches = shared.flatMap { old, others in others.map { Match(old: old, new: $0.key, seconds: $0.value) } }
            .sorted { ($1.seconds, $0.old, $0.new) < ($0.seconds, $1.old, $1.new) }
        var result: [Int: String] = [:]
        var used: Set<Int> = []
        for match in matches where !used.contains(match.old) && result[match.new] == nil {
            result[match.new] = names[match.old]
            used.insert(match.old)
        }
        return result
    }
}

/// Someone who spoke in a meeting, and for how long.
public struct SpeakerTime: Equatable, Sendable {
    public let name: String
    public let seconds: TimeInterval
}

extension Transcript {
    /// Who spoke, in the order they first spoke, with their total speaking time: the people who were there,
    /// which can differ from who was invited.
    public func speakingTime(names: SpeakerNames) -> [SpeakerTime] {
        var order: [String] = []
        var seconds: [String: TimeInterval] = [:]
        for segment in segments {
            let name = names.label(for: segment)
            if seconds[name] == nil { order.append(name) }
            seconds[name, default: 0] += max(0, segment.end - segment.start)
        }
        return order.map { SpeakerTime(name: $0, seconds: seconds[$0] ?? 0) }
    }
}
