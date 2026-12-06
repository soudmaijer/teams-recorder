import Foundation

public struct RecordingSection: Identifiable, Equatable {
    public let title: String
    public let recordings: [Recording]
    public var id: String { title }
}

public enum RecordingSections {
    /// Groups recordings by day ("Vandaag", "Gisteren", or the date), keeping the input order.
    public static func group(
        _ recordings: [Recording], now: Date = Date(), calendar: Calendar = .current, locale: Locale = Locale(identifier: AppLanguage.current)
    ) -> [RecordingSection] {
        var sections: [RecordingSection] = []
        for recording in recordings {
            let title = dayTitle(for: recording.metadata.startedAt, now: now, calendar: calendar, locale: locale)
            if let last = sections.last, last.title == title {
                sections[sections.count - 1] = RecordingSection(title: title, recordings: last.recordings + [recording])
            } else {
                sections.append(RecordingSection(title: title, recordings: [recording]))
            }
        }
        return sections
    }

    /// Recordings whose title or a participant contains `query`, ignoring case.
    public static func filter(_ recordings: [Recording], query: String) -> [Recording] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return recordings }
        return recordings.filter { recording in
            let metadata = recording.metadata
            let searchable = [metadata.displayTitle] + metadata.participants.flatMap { [$0.name, $0.email ?? ""] }
            return searchable.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    static func dayTitle(for date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Vandaag") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Gisteren")
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d MMMM yyyy"
        return formatter.string(from: date)
    }
}
