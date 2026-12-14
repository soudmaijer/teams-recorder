import Foundation
import TeamsRecorderCore

/// What one poll reads from Teams besides the microphone use.
struct TeamsReadRequest: Sendable {
    /// The titles of the Teams windows, while the meeting or the title of a recording is still open.
    let windowTitles: Bool
    /// The names on the video tiles, for an ad-hoc call without attendees.
    let participantNames: Bool
}

/// One poll's reading of Core Audio and the Teams window. Made off the main thread: the reads are slow.
struct TeamsReading: Sendable {
    let readAt: Date
    let usesMicrophone: Bool
    /// Nil when not asked for.
    let windowTitles: [String]?
    /// Nil when not asked for, or when the window shows no meeting title.
    let participantNames: [String]?

    static func read(_ request: TeamsReadRequest) -> TeamsReading {
        let readAt = Date()
        let usesMicrophone = TeamsAudioProcesses.teamsUsesMicrophone()
        let windowTitles = request.windowTitles ? TeamsWindowReader.windowTitles() : nil
        var participantNames: [String]?
        if request.participantNames, let windowTitles, TeamsWindowTitle.meetingTitle(from: windowTitles) != nil {
            participantNames = TeamsWindowReader.participantNames()
        }
        return TeamsReading(readAt: readAt, usesMicrophone: usesMicrophone,
                            windowTitles: windowTitles, participantNames: participantNames)
    }
}
