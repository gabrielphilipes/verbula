import Foundation
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@Suite("J2 filters: chips, menu groups and the filter rule (2b criteria 15-18)")
struct VocabularyFilterTests {
    /// A calendar in a time zone far from UTC, so a day boundary by UTC would give other results.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Sao_Paulo")!
        return calendar
    }()

    /// 2026-12-18 10:00 in São Paulo (13:00 UTC).
    static let now = date(2026, 12, 18, 10, 0)

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    static func context(_ origin: RecordOrigin, _ date: Date = now) -> VocabularyContext {
        VocabularyContext(
            sentence: "s", sentenceTranslation: "x", form: "f", formRanges: [], origin: origin,
            sourceAppName: nil, createdAt: date
        )
    }

    static func word(_ lemma: String, _ wordClass: VocabularyClass?, _ contexts: [VocabularyContext], translation: String = "t") -> VocabularyWord {
        VocabularyWord(
            studyLanguageID: UUID(), key: lemma, lemma: lemma, wordClass: wordClass, translation: translation,
            definition: nil, explanation: nil, createdAt: contexts.last?.createdAt ?? now, contexts: contexts
        )
    }

    static let deploy = word("deploy", .partOfSpeech(.verb), [context(.typed)])
    static let figureOut = word("figure out", .phrasalVerb, [context(.typed), context(.capture, now.addingTimeInterval(-60))])
    static let backlog = word("backlog", .partOfSpeech(.noun), [context(.capture, now.addingTimeInterval(-120))])
    static let thorough = word("thorough", .partOfSpeech(.adjective), [context(.selection, now.addingTimeInterval(-180))])
    static let onTheSamePage = word("on the same page", .expression, [context(.selection, now.addingTimeInterval(-240))])
    static let skim = word("skim", nil, [context(.capture, now.addingTimeInterval(-300))])
    static let all = [deploy, figureOut, backlog, thorough, onTheSamePage, skim]

    static func lemmas(_ query: VocabularyQuery, _ words: [VocabularyWord] = all) -> Set<String> {
        Set(VocabularyList.results(words, matching: query, now: now, calendar: calendar).map(\.lemma))
    }

    static func query(_ text: String = "", _ edit: (inout VocabularyFilters) -> Void) -> VocabularyQuery {
        var filters = VocabularyFilters()
        edit(&filters)
        return VocabularyQuery(text: text, filters: filters)
    }

    // MARK: Criterion 17 - "Todas", chips and menu are one state

    @Test func noFilterKeepsEveryWordAndSelectsTodas() {
        let query = VocabularyQuery()
        #expect(query.filters.isEmpty)
        #expect(Self.lemmas(query) == Set(Self.all.map(\.lemma)))
    }

    @Test func verbosIsVerboAndPhrasalVerbInClasse() {
        var filters = VocabularyFilters()
        filters.verbs = true
        #expect(filters.classes == [.partOfSpeech(.verb), .phrasalVerb])
        #expect(filters.contains(.partOfSpeech(.verb)) && filters.contains(.phrasalVerb))
        #expect(!filters.isEmpty)
        #expect(Self.lemmas(VocabularyQuery(filters: filters)) == ["deploy", "figure out"])
        // Marking both in the menu turns the chip on; unmarking one turns it off.
        var menu = VocabularyFilters()
        menu.set(.partOfSpeech(.verb), true)
        #expect(!menu.verbs)
        menu.set(.phrasalVerb, true)
        #expect(menu.verbs)
        menu.set(.phrasalVerb, false)
        #expect(!menu.verbs)
        // Turning the chip off unmarks both and keeps other classes.
        filters.set(.partOfSpeech(.noun), true)
        filters.verbs = false
        #expect(filters.classes == [.partOfSpeech(.noun)])
    }

    @Test func daCapturaIsCapturaInOrigem() {
        var filters = VocabularyFilters()
        filters.fromCapture = true
        #expect(filters.origins == [.capture])
        var menu = VocabularyFilters()
        menu.set(.capture, true)
        #expect(menu.fromCapture)
        menu.fromCapture = false
        #expect(menu.isEmpty)
    }

    @Test func todasClearsTheFiltersAndKeepsTheSearch() {
        var query = Self.query("fig") { $0.verbs = true; $0.fromCapture = true; $0.set(.last7Days, true) }
        query.filters = VocabularyFilters()
        #expect(query.filters.isEmpty)
        #expect(query.text == "fig")
        #expect(Self.lemmas(query) == ["figure out"])
    }

    // MARK: Criterion 17 - OR inside a group, AND across groups and with the search

    @Test func capturaKeepsAWordWithAtLeastOneCapturedContext() {
        // "figure out" has a typed and a captured context; "deploy" only a typed one.
        #expect(Self.lemmas(Self.query { $0.set(.capture, true) }) == ["figure out", "backlog", "skim"])
    }

    @Test func verbosAndDaCapturaKeepOnlyVerbsWithACapturedContext() {
        #expect(Self.lemmas(Self.query { $0.verbs = true; $0.fromCapture = true }) == ["figure out"])
    }

    @Test func substantivoAndAdjetivoKeepBoth() {
        let query = Self.query { $0.set(.partOfSpeech(.noun), true); $0.set(.partOfSpeech(.adjective), true) }
        #expect(Self.lemmas(query) == ["backlog", "thorough"])
    }

    @Test func originsAreOrInsideTheGroup() {
        let query = Self.query { $0.set(.selection, true); $0.set(.typed, true) }
        #expect(Self.lemmas(query) == ["deploy", "figure out", "thorough", "on the same page"])
    }

    @Test func aWordWithoutClassNeverMatchesAMarkedClass() {
        let query = Self.query { $0.set(.capture, true); $0.set(.partOfSpeech(.noun), true) }
        // "skim" (captured, no class) is out; "backlog" (captured noun) stays.
        #expect(Self.lemmas(query) == ["backlog"])
    }

    @Test func expressionIsItsOwnClass() {
        #expect(Self.lemmas(Self.query { $0.set(.expression, true) }) == ["on the same page"])
        #expect(Self.lemmas(Self.query { $0.set(.phrasalVerb, true) }) == ["figure out"])
    }

    @Test func filtersAndSearchMustAllHold() {
        // The search alone finds "backlog" and "skim" by their translation; the filter keeps nouns.
        let words = [
            Self.word("backlog", .partOfSpeech(.noun), [Self.context(.capture)], translation: "pendências"),
            Self.word("skim", .partOfSpeech(.verb), [Self.context(.capture)], translation: "pendente"),
            Self.word("outage", .partOfSpeech(.noun), [Self.context(.capture)], translation: "interrupção"),
        ]
        #expect(Self.lemmas(VocabularyQuery(text: "pend"), words) == ["backlog", "skim"])
        #expect(Self.lemmas(Self.query("pend") { $0.set(.partOfSpeech(.noun), true) }, words) == ["backlog"])
        #expect(Self.lemmas(Self.query("zzz") { $0.set(.partOfSpeech(.noun), true) }, words).isEmpty)
    }

    @Test func groupsAreAndAcrossThreeGroups() {
        let old = Self.now.addingTimeInterval(-20 * 86_400)
        let words = [
            Self.word("recent", .partOfSpeech(.noun), [Self.context(.capture)]),
            Self.word("old", .partOfSpeech(.noun), [Self.context(.capture, old)]),
            Self.word("typed", .partOfSpeech(.noun), [Self.context(.typed)]),
            Self.word("verb", .partOfSpeech(.verb), [Self.context(.capture)]),
        ]
        let query = Self.query { $0.set(.partOfSpeech(.noun), true); $0.fromCapture = true; $0.set(.last7Days, true) }
        #expect(Self.lemmas(query, words) == ["recent"])
        // Both periods are OR: 7 or 30 days is the 30 days.
        let both = Self.query { $0.set(.partOfSpeech(.noun), true); $0.fromCapture = true; $0.set(.last7Days, true); $0.set(.last30Days, true) }
        #expect(Self.lemmas(both, words) == ["recent", "old"])
    }

    // MARK: Criterion 17 - "Últimos 7 dias" / "Últimos 30 dias" in the system time zone

    @Test func last7DaysIsTodayAndTheSixDaysBefore() {
        let cases: [(Date, Bool)] = [
            (Self.date(2026, 12, 18, 23, 59), true),   // later today
            (Self.date(2026, 12, 18, 0, 0), true),     // start of today
            (Self.date(2026, 12, 12, 0, 0), true),     // start of the 6th day before
            (Self.date(2026, 12, 11, 23, 59), false),  // the 7th day before
            (Self.date(2026, 12, 19, 0, 0), false),    // tomorrow
        ]
        for (date, expected) in cases {
            #expect(VocabularyList.isDate(date, in: .last7Days, now: Self.now, calendar: Self.calendar) == expected, "\(date)")
        }
    }

    @Test func last30DaysIsTodayAndTheTwentyNineDaysBefore() {
        #expect(VocabularyList.isDate(Self.date(2026, 11, 19, 0, 0), in: .last30Days, now: Self.now, calendar: Self.calendar))
        #expect(!VocabularyList.isDate(Self.date(2026, 11, 18, 23, 59), in: .last30Days, now: Self.now, calendar: Self.calendar))
    }

    @Test func dayBoundaryFollowsTheCalendarTimeZone() {
        // 2026-12-12 01:00 UTC is still 2026-12-11 22:00 in São Paulo: out of the 7 days there, in by UTC.
        let date = Date(timeIntervalSince1970: 1_797_037_200) // 2026-12-12T01:00:00Z
        #expect(!VocabularyList.isDate(date, in: .last7Days, now: Self.now, calendar: Self.calendar))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        #expect(VocabularyList.isDate(date, in: .last7Days, now: Self.now, calendar: utc))
    }

    @Test func aWordIsInThePeriodWhenAnyContextIs() {
        let old = Self.date(2026, 11, 1, 12, 0)
        let words = [
            Self.word("mixed", .partOfSpeech(.verb), [Self.context(.typed, old), Self.context(.typed, Self.date(2026, 12, 13, 8, 0))]),
            Self.word("stale", .partOfSpeech(.verb), [Self.context(.typed, old)]),
        ]
        #expect(Self.lemmas(Self.query { $0.set(.last7Days, true) }, words) == ["mixed"])
    }

    // MARK: Criterion 16 - "Classe" lists only the classes the words have

    @Test func classeListsThePresentClassesInTheFieldOrder() {
        #expect(VocabularyList.classes(in: Self.all) == [
            .partOfSpeech(.noun), .partOfSpeech(.verb), .partOfSpeech(.adjective), .phrasalVerb, .expression,
        ])
        #expect(VocabularyList.classes(in: [Self.skim]).isEmpty)
    }

    // MARK: Criterion 18 - the results keep the list's order

    @Test func filteredResultsKeepTheListOrder() {
        let results = VocabularyList.results(Self.all, matching: Self.query { $0.fromCapture = true }, now: Self.now, calendar: Self.calendar)
        #expect(results.map(\.lemma) == ["figure out", "backlog", "skim"])
    }
}
