import Foundation
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@Suite("J2 review filters: \"Vencem hoje\" and the \"Revisão\" group (3a criteria 22, 25, 26)")
struct VocabularyReviewFilterTests {
    static let calendar = VocabularyFilterTests.calendar
    /// 2026-12-18 10:00 in São Paulo.
    static let now = VocabularyFilterTests.now
    static func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        VocabularyFilterTests.date(2026, 12, day, hour, minute)
    }

    static func card(_ state: ReviewCardState, due: Date) -> ReviewCard {
        ReviewCard(state: state, step: nil, stability: 1, difficulty: 5, due: due, lastReview: now.addingTimeInterval(-86_400))
    }

    static func word(_ lemma: String, _ wordClass: VocabularyClass? = .partOfSpeech(.noun), origin: RecordOrigin = .typed, review: ReviewCard?) -> VocabularyWord {
        VocabularyWord(
            studyLanguageID: UUID(), key: lemma, lemma: lemma, wordClass: wordClass, translation: "t",
            definition: nil, explanation: nil, createdAt: now,
            contexts: [VocabularyFilterTests.context(origin)], review: review
        )
    }

    static let thorough = word("thorough", review: nil)                                        // Nova
    static let deploy = word("deploy", .partOfSpeech(.verb), review: card(.review, due: date(18, 23, 59)))  // Vence hoje
    static let eventually = word("eventually", origin: .capture, review: card(.review, due: date(13, 9)))   // overdue: Vence hoje
    static let figureOut = word("figure out", .phrasalVerb, review: card(.learning, due: date(20, 9)))     // Aprendendo
    static let relyOn = word("rely on", .phrasalVerb, review: card(.relearning, due: date(19, 0)))         // Aprendendo (tomorrow 0:00)
    static let outage = word("outage", origin: .capture, review: card(.review, due: date(25, 9)))          // Em dia
    static let all = [thorough, deploy, eventually, figureOut, relyOn, outage]

    static func lemmas(_ filters: VocabularyFilters, now: Date = now) -> Set<String> {
        Set(VocabularyList.results(all, matching: VocabularyQuery(filters: filters), now: now, calendar: calendar).map(\.lemma))
    }

    @Test func vencemHojeChipIsTheVenceHojeItem() {
        var filters = VocabularyFilters()
        #expect(!filters.dueToday)
        filters.dueToday = true
        #expect(filters.statuses == [.dueToday])
        #expect(!filters.isEmpty)
        #expect(Self.lemmas(filters) == ["deploy", "eventually"])
        // The menu item and the chip are the same state.
        var menu = VocabularyFilters()
        menu.set(ReviewStatus.dueToday, true)
        #expect(menu.dueToday)
        menu.dueToday = false
        #expect(menu.statuses.isEmpty && menu.isEmpty)
    }

    @Test func revisaoGroupIsOrInsideAndAndAcrossGroups() {
        var filters = VocabularyFilters()
        filters.set(ReviewStatus.new, true)
        #expect(Self.lemmas(filters) == ["thorough"])
        filters.set(ReviewStatus.learning, true)
        #expect(Self.lemmas(filters) == ["thorough", "figure out", "rely on"])
        filters.set(ReviewStatus.upToDate, true)
        #expect(Self.lemmas(filters) == ["thorough", "figure out", "rely on", "outage"])
        // AND with "Verbos" (verbo + phrasal verb).
        filters.verbs = true
        #expect(Self.lemmas(filters) == ["figure out", "rely on"])
        // AND with "Da captura".
        var capture = VocabularyFilters()
        capture.fromCapture = true
        capture.dueToday = true
        #expect(Self.lemmas(capture) == ["eventually"])
    }

    @Test func todasClearsTheReviewGroupToo() {
        var filters = VocabularyFilters()
        filters.set(ReviewStatus.upToDate, true)
        #expect(!filters.isEmpty)
        filters = VocabularyFilters()
        #expect(Self.lemmas(filters) == Set(Self.all.map(\.lemma)))
    }

    /// Criterion 22 (H4): the filter reads the status at `now`, so the same words move into
    /// "Vence hoje" at local midnight without a new read of the vocabulary.
    @Test func dueTodayFollowsTheDay() {
        var filters = VocabularyFilters()
        filters.dueToday = true
        #expect(Self.lemmas(filters, now: Self.date(18, 23, 59)) == ["deploy", "eventually"])
        #expect(Self.lemmas(filters, now: Self.date(19, 0, 0)) == ["deploy", "eventually", "rely on"])
        #expect(Self.lemmas(filters, now: Self.date(20, 0, 0)) == ["deploy", "eventually", "figure out", "rely on"])
    }
}
