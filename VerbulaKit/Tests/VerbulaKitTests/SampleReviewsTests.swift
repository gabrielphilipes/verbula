#if DEBUG
import Foundation
import SwiftData
import Testing
@testable import Study
@testable import Translate

@MainActor
@Suite("Dev sample reviews (3a criterion 58)")
struct SampleReviewsTests {
    let container: ModelContainer
    let language: StudyLanguage
    let vocabulary: Vocabulary
    let calendar = Calendar(identifier: .gregorian)
    let now = Date(timeIntervalSince1970: 1_797_000_000)

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        language = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(language)
        try container.mainContext.save()
        vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
        _ = try SampleVocabulary.seed(into: vocabulary, studyLanguageID: language.id, pair: SampleVocabularyTests.english)
        // `SampleVocabulary.seed` already seeded with the real clock; start again from a fixed one.
        let context = container.mainContext
        for log in try context.fetch(FetchDescriptor<ReviewLog>()) { context.delete(log) }
        for state in try context.fetch(FetchDescriptor<ReviewState>()) { context.delete(state) }
        try context.save()
        vocabulary.revision += 1
        try SampleReviews.seed(into: vocabulary, studyLanguageID: language.id, now: now, calendar: calendar)
    }

    @Test func todayHasReviewsAndNewWords() {
        let items = vocabulary.reviewItems(studyLanguageID: language.id)
        let logs = vocabulary.reviewLogs(studyLanguageID: language.id)
        let queue = ReviewQueue.today(items: items, logs: logs, limits: .standard, calendar: calendar, now: now)
        #expect(queue.newCount == 2)
        #expect(queue.reviewCount == 4)
        #expect(queue.learningCount == 1)
    }

    @Test func j2ShowsTheFourStatuses() {
        let day = ReviewDay(now: now, calendar: calendar)
        let statuses = Set(vocabulary.reviewItems(studyLanguageID: language.id).map { ReviewStatus.of($0.card, day: day) })
        #expect(statuses == Set(ReviewStatus.allCases))
        let figureOut = vocabulary.reviewItems(studyLanguageID: language.id).first {
            $0.id == vocabulary.word(key: SampleVocabulary.words[0].key, studyLanguageID: language.id)?.id
        }
        #expect(ReviewStatus.detail(figureOut?.card, day: day) == "Aprendendo · próxima em 2 dias")
    }

    @Test func j5HasEightWeeks() {
        let logs = vocabulary.reviewLogs(studyLanguageID: language.id)
        let stats = StudyStats.make(
            wordCreatedAt: [], logs: logs, period: .eightWeeks, calendar: calendar, now: now)
        #expect(stats.weeks.filter { $0.answers > 0 }.count >= 8)
        #expect(!logs.contains { calendar.isDate($0.countsForDay, inSameDayAs: now) })
    }

    @Test func runningTwiceAddsNothing() throws {
        let before = vocabulary.reviewLogs(studyLanguageID: language.id).count
        let again = try SampleReviews.seed(into: vocabulary, studyLanguageID: language.id, now: now, calendar: calendar)
        #expect(again.isEmpty)
        #expect(vocabulary.reviewLogs(studyLanguageID: language.id).count == before)
    }
}
#endif
