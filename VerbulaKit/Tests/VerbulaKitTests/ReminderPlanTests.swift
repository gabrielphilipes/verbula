import Foundation
import Testing
@testable import Study

@Suite("ReminderPlan: the daily reminders to schedule (S5, criteria 37-40, door 5)")
struct ReminderPlanTests {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    static let seven = [12, 3, 4, 5, 6, 7, 8]

    static func date(_ d: Int, _ h: Int = 0, _ min: Int = 0, calendar: Calendar = calendar) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: d, hour: h, minute: min))!
    }

    static func plan(
        isOn: Bool = true,
        minutes: Int = 1140,
        now: Date,
        counts: [Int] = seven,
        last: Date? = nil,
        language: String = "inglês",
        calendar: Calendar = calendar
    ) -> ReminderPlan {
        ReminderPlan(
            isOn: isOn,
            reminderMinutes: minutes,
            day: ReviewDay(now: now, calendar: calendar),
            dueCounts: counts,
            lastScheduledFire: last,
            languageName: language
        )
    }

    @Test func offSchedulesNothing() {
        let plan = Self.plan(isOn: false, now: Self.date(17, 12))
        #expect(plan.requests.isEmpty)
        #expect(plan.lastScheduledFire == nil)
    }

    @Test func sevenDaysWithCardsAtTheReminderTime() {
        let plan = Self.plan(now: Self.date(17, 12))
        #expect(plan.requests.map(\.identifier) == (17...23).map { "review-reminder-2026-12-\($0)" })
        #expect(plan.requests.map(\.fireDate) == (17...23).map { Self.date($0, 19) })
        #expect(plan.requests.allSatisfy { $0.title == "Hora de revisar" })
        #expect(plan.requests.first?.body == "12 cards de inglês para hoje.")
        #expect(plan.lastScheduledFire == Self.date(17, 19))
        let parts = plan.requests[0].fireComponents
        #expect([parts.year, parts.month, parts.day, parts.hour, parts.minute] == [2026, 12, 17, 19, 0])
    }

    @Test func criterion37Examples() {
        // 19:00, 12 for today, 18:00 now → today; 20:00 now → nothing today; tomorrow 0 → nothing tomorrow
        let counts = [12, 0, 4, 0, 0, 0, 1]
        let at18 = Self.plan(now: Self.date(17, 18), counts: counts)
        #expect(at18.requests.map(\.identifier) == [
            "review-reminder-2026-12-17", "review-reminder-2026-12-19", "review-reminder-2026-12-23",
        ])
        let at20 = Self.plan(now: Self.date(17, 20), counts: counts)
        #expect(at20.requests.map(\.identifier) == ["review-reminder-2026-12-19", "review-reminder-2026-12-23"])
        #expect(at20.lastScheduledFire == nil)
    }

    @Test func todayExactlyAtTheTimeIsPast() {
        let plan = Self.plan(now: Self.date(17, 19))
        #expect(plan.requests.first?.identifier == "review-reminder-2026-12-18")
    }

    @Test func singularAndPlural() {
        #expect(ReminderPlan.body(count: 1, languageName: "inglês") == "1 card de inglês para hoje.")
        #expect(ReminderPlan.body(count: 2, languageName: "francês") == "2 cards de francês para hoje.")
        let plan = Self.plan(now: Self.date(17, 12), counts: [1], language: "espanhol")
        #expect(plan.requests.map(\.body) == ["1 card de espanhol para hoje."])
    }

    @Test func missingDaysCountAsZeroAndExtraDaysAreIgnored() {
        #expect(Self.plan(now: Self.date(17, 12), counts: [0, 2]).requests.map(\.identifier) == ["review-reminder-2026-12-18"])
        #expect(Self.plan(now: Self.date(17, 12), counts: []).requests.isEmpty)
        #expect(Self.plan(now: Self.date(17, 12), counts: Array(repeating: 1, count: 10)).requests.count == 7)
        #expect(Self.plan(now: Self.date(17, 12), counts: [-1, 0, 0, 0, 0, 0, 0]).requests.isEmpty)
    }

    @Test func noTwoRemindersOnTheSameDay() {
        let plan = Self.plan(now: Self.date(17, 12))
        #expect(Set(plan.requests.map(\.identifier)).count == plan.requests.count)
    }

    // MARK: criterion 40 (H2)

    @Test func timeMovedLaterAfterTodaysReminderFiredGivesNothingToday() {
        // 19:00 delivered; at 19:30 the time becomes 21:00 → nothing today, tomorrow at 21:00.
        let plan = Self.plan(minutes: 21 * 60, now: Self.date(17, 19, 30), last: Self.date(17, 19))
        #expect(plan.requests.first?.identifier == "review-reminder-2026-12-18")
        #expect(plan.requests.first?.fireDate == Self.date(18, 21))
        #expect(plan.lastScheduledFire == Self.date(17, 19))  // still blocks today
    }

    @Test func timeMovedLaterBeforeTodaysReminderMovesIt() {
        // At 18:00 the time becomes 21:00 → today at 21:00 (the 19:00 one is removed).
        let plan = Self.plan(minutes: 21 * 60, now: Self.date(17, 18), last: Self.date(17, 19))
        #expect(plan.requests.first?.identifier == "review-reminder-2026-12-17")
        #expect(plan.requests.first?.fireDate == Self.date(17, 21))
        #expect(plan.requests.filter { $0.identifier == "review-reminder-2026-12-17" }.count == 1)
        #expect(plan.lastScheduledFire == Self.date(17, 21))
    }

    @Test func timeMovedEarlierIntoThePastSkipsToday() {
        // 21:00 pending, at 19:30 the time becomes 19:00 → already passed: nothing today.
        let plan = Self.plan(minutes: 19 * 60, now: Self.date(17, 19, 30), last: Self.date(17, 21))
        #expect(plan.requests.first?.identifier == "review-reminder-2026-12-18")
        #expect(plan.lastScheduledFire == nil)  // the 21:00 one is removed and never fires
    }

    @Test func rescheduleAfterTodaysFireKeepsTheBlockAcrossReplans() {
        // Midnight not reached yet: a replan at 22:00 (new card saved) still skips today.
        let plan = Self.plan(now: Self.date(17, 22), last: Self.date(17, 19))
        #expect(plan.requests.allSatisfy { $0.identifier != "review-reminder-2026-12-17" })
        #expect(plan.lastScheduledFire == Self.date(17, 19))
    }

    @Test func yesterdaysFireDoesNotBlockToday() {
        let plan = Self.plan(now: Self.date(18, 8), last: Self.date(17, 19))
        #expect(plan.requests.first?.identifier == "review-reminder-2026-12-18")
        #expect(plan.lastScheduledFire == Self.date(18, 19))
    }

    @Test func pendingTodayRemovedWhenTodayHasNoCards() {
        // 18:00, today's 19:00 was pending, then today's queue reached 0 → no request, block cleared.
        let plan = Self.plan(now: Self.date(17, 18), counts: [0, 3], last: Self.date(17, 19))
        #expect(plan.requests.map(\.identifier) == ["review-reminder-2026-12-18"])
        #expect(plan.lastScheduledFire == nil)
    }

    @Test func turningOffAfterTodaysFireKeepsTheBlock() {
        // 19:00 fired, off at 19:10, on again at 19:20 with 21:00 → still nothing today.
        let off = Self.plan(isOn: false, now: Self.date(17, 19, 10), last: Self.date(17, 19))
        #expect(off.requests.isEmpty)
        #expect(off.lastScheduledFire == Self.date(17, 19))
        let on = Self.plan(minutes: 21 * 60, now: Self.date(17, 19, 20), last: off.lastScheduledFire)
        #expect(on.requests.first?.identifier == "review-reminder-2026-12-18")
    }

    @Test func turningOffBeforeTodaysFireClearsTheBlock() {
        let off = Self.plan(isOn: false, now: Self.date(17, 18), last: Self.date(17, 19))
        #expect(off.lastScheduledFire == nil)
        let on = Self.plan(minutes: 21 * 60, now: Self.date(17, 19, 30), last: off.lastScheduledFire)
        #expect(on.requests.first?.identifier == "review-reminder-2026-12-17")
    }

    // MARK: calendar edges

    @Test func identifiersCrossTheYear() {
        let plan = Self.plan(now: Self.date(30, 12))
        #expect(plan.requests.map(\.identifier) == [
            "review-reminder-2026-12-30", "review-reminder-2026-12-31", "review-reminder-2027-01-01",
            "review-reminder-2027-01-02", "review-reminder-2027-01-03", "review-reminder-2027-01-04",
            "review-reminder-2027-01-05",
        ])
    }

    @Test func midnightAndLastMinute() {
        let atMidnight = Self.plan(minutes: 0, now: Self.date(17, 12))
        #expect(atMidnight.requests.first?.fireDate == Self.date(18, 0))
        let lastMinute = Self.plan(minutes: 1439, now: Self.date(17, 12))
        #expect(lastMinute.requests.first?.fireDate == Self.date(17, 23, 59))
        let clamped = Self.plan(minutes: 5000, now: Self.date(17, 12))
        #expect(clamped.requests.first?.fireDate == Self.date(17, 23, 59))
    }

    @Test func daylightSavingKeepsTheLocalTime() {
        var newYork = Calendar(identifier: .gregorian)
        newYork.timeZone = TimeZone(identifier: "America/New_York")!
        let now = newYork.date(from: DateComponents(year: 2026, month: 3, day: 6, hour: 12))!
        let plan = Self.plan(now: now, calendar: newYork)
        // 2026-03-08 springs forward; every reminder stays at 19:00 local.
        #expect(plan.requests.allSatisfy { newYork.component(.hour, from: $0.fireDate) == 19 })
        #expect(plan.requests.map(\.identifier).first == "review-reminder-2026-03-06")
        #expect(plan.requests.count == 7)
    }
}
