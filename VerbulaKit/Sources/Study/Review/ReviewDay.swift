import Foundation

/// The review "today" (door 6, AD-121): the local calendar day, from midnight to midnight.
///
/// A card is due today when its `due` is before the next local midnight, so a card overdue by
/// five days is still "due today" (criterion 6). Every reader (menu bar icon, P0, sidebar, J1, A2,
/// J2) takes its `now` from one `ReviewDay` so they change together (criterion 22).
///
/// Pure value: `now` and `calendar` are injected. The app-side clock that rebuilds it at local
/// midnight and on wake lives in the app.
public struct ReviewDay: Sendable, Equatable {
    /// The moment this day was read at.
    public let now: Date
    public let calendar: Calendar

    public init(now: Date = .now, calendar: Calendar = .current) {
        self.now = now
        self.calendar = calendar
    }

    /// Local midnight that starts the day of `now`.
    public var start: Date { calendar.startOfDay(for: now) }

    /// Local midnight that ends the day of `now` (the start of tomorrow). Uses the calendar, so a
    /// day crossing a daylight-saving change is 23 or 25 hours long.
    public var nextMidnight: Date {
        calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400)
    }

    /// `due < nextMidnight` (door 6): overdue cards are due today too.
    public func isDueToday(_ due: Date) -> Bool { due < nextMidnight }

    /// A word without a card (`nil`, "Nova") is due today (door 1).
    public func isDueToday(_ card: ReviewCard?) -> Bool {
        guard let card else { return true }
        return isDueToday(card.due)
    }

    /// `true` when `date` falls on this local day (`start ≤ date < nextMidnight`).
    public func contains(_ date: Date) -> Bool { date >= start && date < nextMidnight }

    /// The day `days` calendar days away. Its `now` keeps the same local wall-clock time (adjusted
    /// by the calendar when that time does not exist on the target day); only `start` and
    /// `nextMidnight` of a future day are meant to be used by the queue and the reminder forecast.
    public func adding(days: Int) -> ReviewDay {
        let moved = calendar.date(byAdding: .day, value: days, to: now)
            ?? now.addingTimeInterval(TimeInterval(days) * 86_400)
        return ReviewDay(now: moved, calendar: calendar)
    }

    /// `adding(days: 1)`: the day "Adiantar a revisão de amanhã" and "Amanhã vencem <k>" read.
    public var tomorrow: ReviewDay { adding(days: 1) }
}
