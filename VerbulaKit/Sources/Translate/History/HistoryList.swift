import Capabilities
import Foundation

/// Day a group of the J4 list belongs to (criterion 25). The app turns it into "Hoje", "Ontem" or
/// `HistoryList.weekdayAndDate` ("Segunda-feira, 14 dez").
public enum HistoryDay: Sendable, Hashable {
    case today
    case yesterday
    /// Start of an older day.
    case other(Date)
}

/// One day of the J4 list.
public struct HistorySection: Sendable, Hashable, Identifiable {
    /// Start of the day, in the calendar's time zone.
    public let id: Date
    public let day: HistoryDay
    /// Newest first.
    public let entries: [HistoryEntry]
}

/// Rules of the J4 list: pair filter, count, search, order and grouping by day (criteria 25-27).
public enum HistoryList {
    /// Records of the active pair, in either direction (criterion 27: the count is of the active pair).
    /// Compared by canonical tag (1c criterion 59): records written as `pt-BR` before 1c belong to
    /// the pair whose system variant is `pt`, and `zh-Hans` never mixes with `zh-Hant`.
    public static func entries(_ entries: [HistoryEntry], in pair: LanguagePair) -> [HistoryEntry] {
        let languages: Set<String> = [LanguageTag.canonical(pair.native), LanguageTag.canonical(pair.study)]
        return entries.filter {
            languages == [LanguageTag.canonical($0.sourceLanguage), LanguageTag.canonical($0.targetLanguage)]
        }
    }

    /// Criterion 26: source or translation contains `query`, ignoring case and diacritics
    /// ("reuniao" finds "reunião", "BUILD" finds "build"). An empty query matches everything.
    public static func search(_ entries: [HistoryEntry], query: String) -> [HistoryEntry] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return entries }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        return entries.filter {
            $0.sourceText.range(of: term, options: options) != nil
                || $0.translatedText.range(of: term, options: options) != nil
        }
    }

    /// Criterion 25: newest first, grouped by day in `calendar`'s time zone (the system's in the app).
    public static func sections(_ entries: [HistoryEntry], now: Date, calendar: Calendar) -> [HistorySection] {
        let sorted = entries.sorted { $0.createdAt > $1.createdAt }
        var sections: [HistorySection] = []
        var currentDay: Date?
        var current: [HistoryEntry] = []

        func flush() {
            guard let day = currentDay, !current.isEmpty else { return }
            sections.append(HistorySection(id: day, day: Self.day(of: day, now: now, calendar: calendar), entries: current))
        }

        for entry in sorted {
            let day = calendar.startOfDay(for: entry.createdAt)
            if day != currentDay {
                flush()
                currentDay = day
                current = []
            }
            current.append(entry)
        }
        flush()
        return sections
    }

    /// "Hoje", "Ontem" or an older day.
    public static func day(of date: Date, now: Date, calendar: Calendar) -> HistoryDay {
        let start = calendar.startOfDay(for: date)
        let today = calendar.startOfDay(for: now)
        if start == today { return .today }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: today), start == yesterday {
            return .yesterday
        }
        return .other(start)
    }

    /// "Segunda-feira, 14 dez": full weekday with a capital first letter, day and short month
    /// without the trailing period that pt-BR adds ("dez.").
    public static func weekdayAndDate(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = "EEEE, d MMM"
        var text = formatter.string(from: date)
        if text.hasSuffix(".") { text.removeLast() }
        guard let first = text.first else { return text }
        return String(first).uppercased(with: locale) + text.dropFirst()
    }

    /// "09:15", 24-hour, as in the canvas.
    public static func time(_ date: Date, calendar: Calendar) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
