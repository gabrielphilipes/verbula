import Capabilities
import Foundation
import Testing
@testable import Translate

@Suite("History list rules (criteria 25-27)")
struct HistoryListTests {
    static let saoPaulo = TimeZone(identifier: "America/Sao_Paulo")!
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = saoPaulo
        return calendar
    }

    /// 2026-12-17 10:00 in São Paulo.
    static let now = date(2026, 12, 17, 10, 0)

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func entry(
        _ source: String, _ translation: String = "t", at date: Date,
        from: String = "en", to: String = "pt-BR"
    ) -> HistoryEntry {
        HistoryEntry(
            sourceText: source, translatedText: translation,
            sourceLanguage: from, targetLanguage: to, origin: .typed, createdAt: date
        )
    }

    @Test func dayLabels() {
        let calendar = Self.calendar
        #expect(HistoryList.day(of: Self.date(2026, 12, 16, 23, 59), now: Self.now, calendar: calendar) == .yesterday)
        #expect(HistoryList.day(of: Self.date(2026, 12, 17, 0, 1), now: Self.now, calendar: calendar) == .today)
        let monday = Self.date(2026, 12, 14, 16, 30)
        #expect(HistoryList.day(of: monday, now: Self.now, calendar: calendar) == .other(calendar.startOfDay(for: monday)))
    }

    @Test func dayFollowsTheTimeZone() {
        // 02:30 UTC on Dec 17 is 23:30 on Dec 16 in São Paulo → "Ontem" there, "Hoje" in UTC.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let instant = utc.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 2, minute: 30))!
        let now = utc.date(from: DateComponents(year: 2026, month: 12, day: 17, hour: 13))!
        #expect(HistoryList.day(of: instant, now: now, calendar: Self.calendar) == .yesterday)
        #expect(HistoryList.day(of: instant, now: now, calendar: utc) == .today)
    }

    @Test func weekdayAndDate() {
        let text = HistoryList.weekdayAndDate(
            Self.date(2026, 12, 14, 16, 30), calendar: Self.calendar, locale: Locale(identifier: "pt-BR")
        )
        #expect(text == "Segunda-feira, 14 dez")
    }

    @Test func time() {
        #expect(HistoryList.time(Self.date(2026, 12, 17, 9, 15), calendar: Self.calendar) == "09:15")
        #expect(HistoryList.time(Self.date(2026, 12, 16, 17, 3), calendar: Self.calendar) == "17:03")
    }

    @Test func sectionsNewestFirstGroupedByDay() {
        let entries = [
            Self.entry("monday", at: Self.date(2026, 12, 14, 16, 30)),
            Self.entry("today early", at: Self.date(2026, 12, 17, 0, 1)),
            Self.entry("yesterday late", at: Self.date(2026, 12, 16, 23, 59)),
            Self.entry("today", at: Self.date(2026, 12, 17, 9, 15)),
            Self.entry("yesterday", at: Self.date(2026, 12, 16, 11, 48)),
        ]
        let sections = HistoryList.sections(entries, now: Self.now, calendar: Self.calendar)
        #expect(sections.map(\.day) == [
            .today, .yesterday, .other(Self.calendar.startOfDay(for: Self.date(2026, 12, 14, 0, 0))),
        ])
        #expect(sections.map { $0.entries.map(\.sourceText) } == [
            ["today", "today early"], ["yesterday late", "yesterday"], ["monday"],
        ])
    }

    @Test func searchIgnoresCaseAndDiacritics() {
        let entries = [
            Self.entry("Preciso remarcar a reunião", "I need to reschedule the meeting", at: Self.now, from: "pt-BR", to: "en"),
            Self.entry("We need to figure out why the build keeps failing", "Precisamos descobrir", at: Self.now),
            Self.entry("Thanks", "Obrigado", at: Self.now),
        ]
        #expect(HistoryList.search(entries, query: "reuniao").map(\.sourceText) == ["Preciso remarcar a reunião"])
        #expect(HistoryList.search(entries, query: "BUILD").map(\.translatedText) == ["Precisamos descobrir"])
        #expect(HistoryList.search(entries, query: "obrigado").count == 1) // translation side
        #expect(HistoryList.search(entries, query: "  ").count == 3)
        #expect(HistoryList.search(entries, query: "zzz").isEmpty)
    }

    @Test func countIsOfTheActivePairNotTheSearch() {
        let entries = [
            Self.entry("a", at: Self.now),
            Self.entry("b", at: Self.now, from: "pt-BR", to: "en"),
            Self.entry("c", at: Self.now, from: "es", to: "pt-BR"),
        ]
        let inPair = HistoryList.entries(entries, in: pair)
        #expect(inPair.map(\.sourceText) == ["a", "b"])
        #expect(HistoryList.search(inPair, query: "a").count == 1)
        #expect(inPair.count == 2)
    }
}
