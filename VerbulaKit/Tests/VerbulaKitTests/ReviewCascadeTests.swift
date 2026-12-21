import Foundation
import SwiftData
import Testing
@testable import Study
@testable import Translate

/// Criterion 4 (door 1, 2b criterion 28): deleting a word or a study language takes its
/// `ReviewState` and its `ReviewLog`s by the cascade; none is left in the store.
@MainActor
@Suite("Deleting a word or a language deletes its review (phase 3a criterion 4)")
struct ReviewCascadeTests {
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    let store = TestDefaults()

    private func addWords(_ count: Int, to language: StudyLanguageEntry, in container: ModelContainer) throws -> [UUID] {
        let context = container.mainContext
        let row = try #require(try context.fetch(FetchDescriptor<StudyLanguage>()).first { $0.id == language.id })
        var ids: [UUID] = []
        for index in 0..<count {
            let entry = WordEntry(
                studyLanguageID: language.id, key: "word\(index)", lemma: "word\(index)", partOfSpeech: nil,
                translation: "palavra", definition: nil, explanation: nil, createdAt: Self.base
            )
            context.insert(entry)
            entry.studyLanguage = row
            let occurrence = Occurrence(
                sentence: "A word\(index).", sentenceTranslation: "Uma palavra.", form: "word\(index)",
                formRange: [2, 5], origin: "typed", sourceAppName: nil, createdAt: Self.base
            )
            context.insert(occurrence)
            occurrence.word = entry
            ids.append(entry.id)
        }
        try context.save()
        return ids
    }

    /// Two answers per word through `Vocabulary.answer`: one `ReviewState` and two `ReviewLog`s each.
    private func answerTwice(_ ids: [UUID], languageID: UUID, vocabulary: Vocabulary) throws {
        for id in ids {
            for (rating, before) in [(ReviewRating.good, ReviewCardState.new), (.good, .learning)] {
                try vocabulary.answer(
                    wordID: id,
                    card: ReviewCard(
                        state: .learning, step: 1, stability: 2.3, difficulty: 2.1,
                        due: Self.base.addingTimeInterval(600), lastReview: Self.base
                    ),
                    log: ReviewLogRecord(
                        wordID: id, studyLanguageID: languageID, rating: rating, stateBefore: before,
                        reviewedAt: Self.base, countsForDay: Self.base, clearedQueue: false, durationSeconds: nil
                    )
                )
            }
        }
    }

    private func count<T: PersistentModel>(_ type: T.Type, in container: ModelContainer) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<T>())
    }

    @Test func deletingAWordDeletesItsStateAndLogs() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = StudyLanguages(container: container, defaults: store.defaults) { Self.base }
        let english = languages.choose(native: "pt-BR", study: "en")
        let ids = try addWords(2, to: english, in: container)
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }
        try answerTwice(ids, languageID: english.id, vocabulary: vocabulary)
        #expect(try count(ReviewState.self, in: container) == 2)
        #expect(try count(ReviewLog.self, in: container) == 4)

        try vocabulary.deleteWord(id: ids[0])

        #expect(try count(ReviewState.self, in: container) == 1)
        #expect(try count(ReviewLog.self, in: container) == 2)
        let fresh = ModelContext(container)
        #expect(try fresh.fetch(FetchDescriptor<ReviewState>()).map(\.wordID) == [ids[1]])
        #expect(try fresh.fetch(FetchDescriptor<ReviewLog>()).allSatisfy { $0.word?.id == ids[1] })
        #expect(vocabulary.reviewItems(studyLanguageID: english.id).map(\.id) == [ids[1]])
        #expect(Set(vocabulary.reviewLogs(studyLanguageID: english.id).map(\.wordID)) == [ids[1]])
    }

    @Test func deletingAStudyLanguageDeletesEveryStateAndLogOfIt() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = StudyLanguages(container: container, defaults: store.defaults) { Self.base }
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        let englishIDs = try addWords(2, to: english, in: container)
        let spanishIDs = try addWords(3, to: spanish, in: container)
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }
        try answerTwice(englishIDs, languageID: english.id, vocabulary: vocabulary)
        try answerTwice(spanishIDs, languageID: spanish.id, vocabulary: vocabulary)
        #expect(try count(ReviewState.self, in: container) == 5)
        #expect(try count(ReviewLog.self, in: container) == 10)
        #expect(vocabulary.reviewLogs(studyLanguageID: spanish.id).count == 6)

        try vocabulary.deleteStudyLanguage(id: spanish.id, languages: languages)

        #expect(try count(ReviewState.self, in: container) == 2)
        #expect(try count(ReviewLog.self, in: container) == 4)
        let fresh = ModelContext(container)
        #expect(Set(try fresh.fetch(FetchDescriptor<ReviewState>()).map(\.wordID)) == Set(englishIDs))
        #expect(try fresh.fetch(FetchDescriptor<ReviewLog>()).allSatisfy { $0.studyLanguageID == english.id })
        #expect(vocabulary.reviewItems(studyLanguageID: spanish.id).isEmpty)
        #expect(vocabulary.reviewLogs(studyLanguageID: spanish.id).isEmpty)
        #expect(vocabulary.reviewLogs(studyLanguageID: english.id).count == 4)
    }
}
