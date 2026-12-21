import Foundation

/// One local notification to schedule (door 5): a non-repeating `UNCalendarNotificationTrigger`
/// built from `fireComponents`, under the identifier `review-reminder-<yyyy-MM-dd>`.
public struct ReminderRequest: Sendable, Equatable {
    public let identifier: String
    public let fireDate: Date
    /// Year, month, day, hour and minute of `fireDate` in the plan's calendar (for the trigger).
    public let fireComponents: DateComponents
    public let title: String
    public let body: String
}

/// The reminders to schedule for the next 7 days (S5, criteria 37–40, door 5, AD-123).
///
/// The `ReminderScheduler` (app) removes every pending request with `identifierPrefix` and adds
/// `requests`; then it stores `lastScheduledFire` in `reminder.lastScheduledFire`.
///
/// Rules:
/// - nothing when the reminder is off (turning it off removes everything);
/// - one request per day, at `reminderMinutes` local time, for today and the next 6 days, only
///   for days whose forecast count is above 0 (only the active study language, AD-112);
/// - today only if its time is still ahead of `now` (strictly);
/// - today never again once today's reminder has fired: when `lastScheduledFire` is on today and
///   not after `now`, today gets nothing, even if the time moved later (H2, criterion 40).
public struct ReminderPlan: Sendable, Equatable {
    public static let identifierPrefix = "review-reminder-"
    public static let title = "Hora de revisar"
    /// Today and the next 6 days.
    public static let horizonDays = 7

    public let requests: [ReminderRequest]
    /// The value to store in `reminder.lastScheduledFire` after scheduling: today's fire date when
    /// today has a request; otherwise the previous value if it is today and already passed (it
    /// fired, so it still blocks a second one); otherwise `nil` (a pending reminder for today that
    /// is removed and not replaced never fires, so it must not block a later one).
    public let lastScheduledFire: Date?

    /// - Parameters:
    ///   - isOn: `reminder.isOn` (and notifications allowed; the scheduler checks the permission).
    ///   - reminderMinutes: `reminder.minutes`, minutes since local 0:00 (clamped to 0…1439).
    ///   - day: the review day of `now`; its calendar decides midnights, fire dates and identifiers.
    ///   - dueCounts: the active language's forecast count for each day, index 0 = today
    ///     (`ReviewQueue` for that day with the limits, criterion 38). Missing days count as 0;
    ///     entries past index 6 are ignored.
    ///   - lastScheduledFire: `reminder.lastScheduledFire`.
    ///   - languageName: the active study language as the body shows it ("inglês").
    public init(
        isOn: Bool,
        reminderMinutes: Int,
        day: ReviewDay,
        dueCounts: [Int],
        lastScheduledFire: Date?,
        languageName: String
    ) {
        let now = day.now
        let previousPassedToday = lastScheduledFire.map { day.contains($0) && $0 <= now } ?? false
        let carried = previousPassedToday ? lastScheduledFire : nil

        guard isOn else {
            requests = []
            self.lastScheduledFire = carried
            return
        }

        let minutes = min(max(reminderMinutes, 0), 1439)
        var planned: [ReminderRequest] = []
        var todayFire: Date?
        for offset in 0..<Self.horizonDays {
            let count = offset < dueCounts.count ? dueCounts[offset] : 0
            guard count > 0 else { continue }
            let target = day.adding(days: offset)
            guard let fire = Self.fireDate(on: target, minutes: minutes) else { continue }
            if offset == 0 {
                guard fire > now, !previousPassedToday else { continue }
                todayFire = fire
            }
            planned.append(Self.request(fire: fire, day: target, count: count, languageName: languageName))
        }
        requests = planned
        self.lastScheduledFire = todayFire ?? carried
    }

    /// "<n> cards de <idioma> para hoje." / "1 card de <idioma> para hoje." (criterion 40, AD-120).
    public static func body(count: Int, languageName: String) -> String {
        "\(count) \(count == 1 ? "card" : "cards") de \(languageName) para hoje."
    }

    /// `review-reminder-<yyyy-MM-dd>` of the local day of `day` (door 5).
    public static func identifier(for day: ReviewDay) -> String {
        let parts = day.calendar.dateComponents([.year, .month, .day], from: day.start)
        let y = parts.year ?? 0, m = parts.month ?? 0, d = parts.day ?? 0
        return identifierPrefix + String(format: "%04d-%02d-%02d", y, m, d)
    }

    /// The local time `minutes` after the start of `day`. When that time does not exist on the
    /// day (daylight saving), the calendar moves it to the next valid time.
    static func fireDate(on day: ReviewDay, minutes: Int) -> Date? {
        day.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day.start)
    }

    private static func request(fire: Date, day: ReviewDay, count: Int, languageName: String) -> ReminderRequest {
        var components = day.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        components.calendar = nil
        components.timeZone = nil
        return ReminderRequest(
            identifier: identifier(for: day),
            fireDate: fire,
            fireComponents: components,
            title: title,
            body: body(count: count, languageName: languageName)
        )
    }
}
