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
        let formatter = dateFormatter(calendar: calendar, locale: locale)
        var sections: [RecordingSection] = []
        var currentTitle: String?
        var current: [Recording] = []
        for recording in recordings {
            let title = dayTitle(for: recording.metadata.startedAt, now: now, calendar: calendar, formatter: formatter)
            if title != currentTitle, let currentTitle {
                sections.append(RecordingSection(title: currentTitle, recordings: current))
                current = []
            }
            currentTitle = title
            current.append(recording)
        }
        if let currentTitle { sections.append(RecordingSection(title: currentTitle, recordings: current)) }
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

    /// One formatter per grouping call, not one per recording.
    private static func dateFormatter(calendar: Calendar, locale: Locale) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "EEEE d MMMM yyyy"
        return formatter
    }

    static func dayTitle(for date: Date, now: Date, calendar: Calendar, formatter: DateFormatter) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return String(localized: "Vandaag") }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return String(localized: "Gisteren")
        }
        return formatter.string(from: date)
    }
}
