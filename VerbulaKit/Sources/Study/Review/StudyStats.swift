import Foundation

/// The J5 period menu (criterion 50, AD-119).
public enum StudyStatsPeriod: Int, Sendable, CaseIterable, Identifiable {
    case fourWeeks = 4      // "Últimas 4 semanas"
    case eightWeeks = 8     // "Últimas 8 semanas" (default)
    case twelveWeeks = 12   // "Últimas 12 semanas"
    case sixMonths = 26     // "Últimos 6 meses"

    public static let standard = StudyStatsPeriod.eightWeeks

    public var id: Int { rawValue }
    /// Number of weeks shown, the current one included.
    public var weeks: Int { rawValue }
}

/// The three J5 series of one study language over a period (criteria 49–57).
///
/// Weeks start on Monday in the calendar's time zone and the current week is the last one, even when
/// incomplete (criterion 50). Inputs are values of **one** study language; the caller filters.
/// - "Palavras salvas por semana": words by `createdAt` (a new context of an old word is not a new word).
/// - "Dias com revisão concluída": a day is completed when some log with `countsForDay` that day has
///   `clearedQueue` (AD-114); a past day without one, including a day with nothing to review, is not.
/// - "Taxa de acerto nas revisões": answers other than "Errei" / all answers, by `reviewedAt` (AD-113).
public struct StudyStats: Sendable, Equatable {
    public enum DayStatus: Sendable, Equatable {
        /// "revisão concluída"
        case completed
        /// "sem revisão": today or a past day without a cleared queue.
        case notCompleted
        /// "a vir": after today, in the current week.
        case upcoming
    }

    public struct Day: Sendable, Equatable {
        /// Local midnight.
        public let date: Date
        public let status: DayStatus
    }

    public struct Week: Sendable, Equatable {
        /// Monday, local midnight.
        public let start: Date
        /// `WordEntry`s created in the week.
        public let savedWords: Int
        /// Monday to Sunday.
        public let days: [Day]
        /// Answers with `reviewedAt` in the week.
        public let answers: Int
        /// Answers other than "Errei".
        public let correctAnswers: Int

        /// Percent rounded; `nil` ("—", no point) without answers (criterion 53).
        public var accuracyPercent: Int? {
            guard answers > 0 else { return nil }
            return Int((Double(correctAnswers) * 100 / Double(answers)).rounded(.toNearestOrAwayFromZero))
        }

        /// "<c>" of "<c> de <d> dias nesta semana até agora".
        public var completedDays: Int { days.count { $0.status == .completed } }
        /// "<d>": days up to today, inclusive (all 7 in a past week).
        public var elapsedDays: Int { days.count { $0.status != .upcoming } }
    }

    /// The targets drawn as dashed lines (PRD, Métricas de sucesso).
    public static let savedWordsTarget = 15
    public static let completedDaysTarget = 5
    public static let accuracyTargetPercent = 85

    public let period: StudyStatsPeriod
    /// Oldest first; the last one is the current week.
    public let weeks: [Week]

    public var currentWeek: Week { weeks[weeks.count - 1] }

    /// No words and no answers in the period: zeros, "—" and "Os gráficos se enchem…" (criterion 54).
    public var isEmpty: Bool { weeks.allSatisfy { $0.savedWords == 0 && $0.answers == 0 } }

    public static func make(
        wordCreatedAt: [Date],
        logs: [ReviewLogRecord],
        period: StudyStatsPeriod,
        calendar: Calendar,
        now: Date
    ) -> StudyStats {
        let today = calendar.startOfDay(for: now)
        let currentMonday = monday(of: today, calendar: calendar)
        let completed = completedDaySet(logs: logs, calendar: calendar)

        let weeks = (0..<period.weeks).reversed().map { back -> Week in
            let start = addDays(-7 * back, to: currentMonday, calendar: calendar)
            let end = addDays(7, to: start, calendar: calendar)
            let days = (0..<7).map { offset -> Day in
                let date = addDays(offset, to: start, calendar: calendar)
                let status: DayStatus =
                    date > today ? .upcoming : completed.contains(date) ? .completed : .notCompleted
                return Day(date: date, status: status)
            }
            let weekLogs = logs.filter { $0.reviewedAt >= start && $0.reviewedAt < end }
            return Week(
                start: start,
                savedWords: wordCreatedAt.count { $0 >= start && $0 < end },
                days: days,
                answers: weekLogs.count,
                correctAnswers: weekLogs.count { $0.rating != .again }
            )
        }
        return StudyStats(period: period, weeks: weeks)
    }

    /// "Você revisou em <d> dos últimos 7 dias" (criterion 44): completed days among today and the
    /// `days - 1` before it.
    public static func completedDays(
        inLast days: Int = 7, logs: [ReviewLogRecord], calendar: Calendar, now: Date
    ) -> Int {
        let today = calendar.startOfDay(for: now)
        let completed = completedDaySet(logs: logs, calendar: calendar)
        return (0..<max(0, days)).count { completed.contains(addDays(-$0, to: today, calendar: calendar)) }
    }

    // MARK: - Private

    private static func completedDaySet(logs: [ReviewLogRecord], calendar: Calendar) -> Set<Date> {
        Set(logs.lazy.filter(\.clearedQueue).map { calendar.startOfDay(for: $0.countsForDay) })
    }

    /// Monday on or before `day` (local midnight).
    private static func monday(of day: Date, calendar: Calendar) -> Date {
        let weekday = calendar.component(.weekday, from: day)  // 1 = Sunday … 7 = Saturday
        return addDays(-((weekday + 5) % 7), to: day, calendar: calendar)
    }

    private static func addDays(_ days: Int, to day: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: calendar.date(byAdding: .day, value: days, to: day) ?? day)
    }
}
