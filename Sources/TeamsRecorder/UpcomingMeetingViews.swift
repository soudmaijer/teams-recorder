import AppKit
import SwiftUI
import TeamsRecorderCore

/// A meeting of today in the list on the left: time, title, and whether it runs now.
struct UpcomingMeetingRow: View {
    let meeting: CalendarMeeting

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(meeting.title.isEmpty ? String(localized: "Zonder titel") : meeting.title)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 8) {
                Text(UpcomingMeetingFormat.timeRange(meeting))
                if UpcomingMeetingFormat.isRunning(meeting) {
                    Text("Nu bezig").foregroundStyle(.red)
                }
                if meeting.isTeamsMeeting {
                    Image(systemName: "video").help("Teams-meeting")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }
}

/// The details of a meeting still to come, with a button that opens it in Teams.
struct UpcomingMeetingDetailView: View {
    let meeting: CalendarMeeting

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(meeting.title.isEmpty ? String(localized: "Zonder titel") : meeting.title)
                        .font(.largeTitle.bold())
                    HStack(spacing: 20) {
                        Label(meeting.start.formatted(date: .complete, time: .omitted), systemImage: "calendar")
                        Label(UpcomingMeetingFormat.timeRange(meeting), systemImage: "clock")
                        if UpcomingMeetingFormat.isRunning(meeting) {
                            Label("Nu bezig", systemImage: "dot.radiowaves.left.and.right").foregroundStyle(.red)
                        }
                    }
                    .foregroundStyle(.secondary)
                }
                if let url = meeting.joinURL {
                    Button {
                        NSWorkspace.shared.open(url)
                    } label: {
                        Label("Deelnemen in Teams", systemImage: "video")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Text("De opname start vanzelf zodra de call loopt.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Divider()
                VStack(alignment: .leading, spacing: 8) {
                    Text("Deelnemers").font(.headline)
                    InviteeList(organizer: meeting.organizer, invitees: meeting.invitees)
                }
                if let notes = meeting.notes {
                    Divider()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Beschrijving").font(.headline)
                        InvitationTextView(text: notes)
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

enum UpcomingMeetingFormat {
    static func timeRange(_ meeting: CalendarMeeting) -> String {
        let time = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(meeting.start.formatted(time)) – \(meeting.end.formatted(time))"
    }

    static func isRunning(_ meeting: CalendarMeeting, now: Date = Date()) -> Bool {
        meeting.start <= now && now < meeting.end
    }
}
