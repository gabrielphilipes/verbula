import Foundation
import SwiftData
import Testing
@testable import Study
@testable import Translate

/// `Vocabulary.answer` and the review reads (phase 3a doors 1, 2; criteria 2, 14, 16, 22).
@MainActor
@Suite("Vocabulary review: answer, items and logs (phase 3a criteria 2, 14, 16, 22)")
struct VocabularyReviewTests {
    struct Failure: Error {}

    static let base = Date(timeIntervalSince1970: 1_800_000_000)
    static let day = Date(timeIntervalSince1970: 1_799_971_200)

    let store = TestDefaults()

    /// One language with `count` words ("word0" oldest), each with one context. Returns their ids.
    private func setUp(words count: Int) throws -> (ModelContainer, UUID, [UUID]) {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = StudyLanguages(container: container, defaults: store.defaults) { Self.base }
        let language = languages.choose(native: "pt-BR", study: "en")
        let context = container.mainContext
        let row = try #require(try context.fetch(FetchDescriptor<StudyLanguage>()).first { $0.id == language.id })
        var ids: [UUID] = []
        for index in 0..<count {
            let entry = WordEntry(
                studyLanguageID: language.id, key: "word\(index)", lemma: "word\(index)", partOfSpeech: "noun",
                translation: "palavra", definition: nil, explanation: nil,
                createdAt: Self.base.addingTimeInterval(Double(index))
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
        return (container, language.id, ids)
    }

    private func card(_ state: ReviewCardState, due: TimeInterval, step: Int? = 0) -> ReviewCard {
        ReviewCard(
            state: state, step: step, stability: 0.212, difficulty: 6.4133,
            due: Self.base.addingTimeInterval(due), lastReview: Self.base
        )
    }

    private func log(
        _ wordID: UUID, _ languageID: UUID, _ rating: ReviewRating, before: ReviewCardState, at offset: TimeInterval = 0,
        cleared: Bool = false
    ) -> ReviewLogRecord {
        ReviewLogRecord(
            wordID: wordID, studyLanguageID: languageID, rating: rating, stateBefore: before,
            reviewedAt: Self.base.addingTimeInterval(offset), countsForDay: Self.day, clearedQueue: cleared,
            durationSeconds: 3.5
        )
    }

    private func count<T: PersistentModel>(_ type: T.Type, in container: ModelContainer) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<T>())
    }

    // Criterion 2
    @Test func everyWordStartsNewWithNoLogs() throws {
        let (container, languageID, ids) = try setUp(words: 3)
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }

        let items = vocabulary.reviewItems(studyLanguageID: languageID)
        #expect(Set(items.map(\.id)) == Set(ids))
        #expect(items.allSatisfy { $0.card == nil })
        #expect(items.first { $0.id == ids[1] }?.createdAt == Self.base.addingTimeInterval(1))
        #expect(vocabulary.reviewLogs(studyLanguageID: languageID).isEmpty)
        #expect(vocabulary.words(studyLanguageID: languageID).allSatisfy { $0.review == nil })
        #expect(vocabulary.reviewItems(studyLanguageID: UUID()).isEmpty)
    }

    // Criterion 14
    @Test func theFirstAnswerCreatesTheStateAndOneLog() throws {
        let (container, languageID, ids) = try setUp(words: 2)
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }
        let revision = vocabulary.revision
        let learning = card(.learning, due: 60)

        try vocabulary.answer(wordID: ids[0], card: learning, log: log(ids[0], languageID, .again, before: .new, cleared: true))

        #expect(vocabulary.revision == revision + 1)
        #expect(try count(ReviewState.self, in: container) == 1)
        #expect(try count(ReviewLog.self, in: container) == 1)
        let items = vocabulary.reviewItems(studyLanguageID: languageID)
        #expect(items.first { $0.id == ids[0] }?.card == learning)
        #expect(items.first { $0.id == ids[1] }?.card == nil)
        #expect(vocabulary.reviewLogs(studyLanguageID: languageID) == [
            log(ids[0], languageID, .again, before: .new, cleared: true),
        ])
        // Criterion 22 (H4): the J2 copy carries the stored state, not a status.
        #expect(vocabulary.vocabularyWord(id: ids[0], studyLanguageID: languageID)?.review == learning)
        #expect(vocabulary.vocabularyWord(id: ids[1], studyLanguageID: languageID)?.review == nil)

        // On disk, through a fresh context.
        let fresh = ModelContext(container)
        let state = try #require(try fresh.fetch(FetchDescriptor<ReviewState>()).first)
        #expect(state.wordID == ids[0])
        #expect(state.word?.id == ids[0])
        #expect(state.state == 1)
        #expect(state.step == 0)
        let row = try #require(try fresh.fetch(FetchDescriptor<ReviewLog>()).first)
        #expect(row.word?.id == ids[0])
        #expect(row.studyLanguageID == languageID)
        #expect(row.rating == 1)
        #expect(row.stateBefore == 0)
        #expect(row.countsForDay == Self.day)
        #expect(row.clearedQueue)
        #expect(row.durationSeconds == 3.5)
    }

    @Test func laterAnswersReplaceTheStateAndAddLogsInOrder() throws {
        let (container, languageID, ids) = try setUp(words: 1)
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }
        let review = card(.review, due: 8 * 86_400, step: nil)

        try vocabulary.answer(wordID: ids[0], card: card(.learning, due: 600, step: 1), log: log(ids[0], languageID, .good, before: .new))
        try vocabulary.answer(wordID: ids[0], card: review, log: log(ids[0], languageID, .easy, before: .learning, at: 600))

        #expect(try count(ReviewState.self, in: container) == 1)
        #expect(try count(ReviewLog.self, in: container) == 2)
        #expect(vocabulary.reviewItems(studyLanguageID: languageID).first?.card == review)
        #expect(vocabulary.words(studyLanguageID: languageID).first?.review == review)
        let logs = vocabulary.reviewLogs(studyLanguageID: languageID)
        #expect(logs.map(\.rating) == [.good, .easy])
        #expect(logs.map(\.stateBefore) == [.new, .learning])
    }

    // Criterion 16
    @Test func aFailedSaveChangesNothingAndThrows() throws {
        let (container, languageID, ids) = try setUp(words: 1)
        var fail = true
        let vocabulary = Vocabulary(container: container, isPersistent: true) { scratch in
            if fail { throw Failure() }
            try scratch.save()
        }
        let first = card(.learning, due: 60)
        // The first answer of a new word.
        #expect(throws: Failure.self) {
            try vocabulary.answer(wordID: ids[0], card: first, log: log(ids[0], languageID, .again, before: .new))
        }
        #expect(vocabulary.revision == 0)
        #expect(try count(ReviewState.self, in: container) == 0)
        #expect(try count(ReviewLog.self, in: container) == 0)
        #expect(vocabulary.reviewItems(studyLanguageID: languageID).first?.card == nil)
        #expect(!container.mainContext.hasChanges)

        // An answer to a word that already has a state.
        fail = false
        try vocabulary.answer(wordID: ids[0], card: first, log: log(ids[0], languageID, .again, before: .new))
        fail = true
        let saved = vocabulary.revision
        #expect(throws: Failure.self) {
            try vocabulary.answer(
                wordID: ids[0], card: card(.learning, due: 600, step: 1),
                log: log(ids[0], languageID, .good, before: .learning, at: 60)
            )
        }
        #expect(vocabulary.revision == saved)
        #expect(try count(ReviewState.self, in: container) == 1)
        #expect(try count(ReviewLog.self, in: container) == 1)
        #expect(vocabulary.reviewItems(studyLanguageID: languageID).first?.card == first)
        #expect(!container.mainContext.hasChanges)
        let state = try #require(try ModelContext(container).fetch(FetchDescriptor<ReviewState>()).first)
        #expect(state.step == 0)
        #expect(state.due == first.due)

        // The same answer tried again goes through.
        fail = false
        try vocabulary.answer(
            wordID: ids[0], card: card(.learning, due: 600, step: 1),
            log: log(ids[0], languageID, .good, before: .learning, at: 60)
        )
        #expect(try count(ReviewLog.self, in: container) == 2)
    }

    @Test func refusesAnInMemoryStoreAndAMissingWord() throws {
        let (container, languageID, ids) = try setUp(words: 1)
        let memory = Vocabulary(container: container, isPersistent: false) { try $0.save() }
        #expect(throws: VocabularyError.notPersistent) {
            try memory.answer(wordID: ids[0], card: card(.learning, due: 60), log: log(ids[0], languageID, .again, before: .new))
        }
        let vocabulary = Vocabulary(container: container, isPersistent: true) { try $0.save() }
        let missing = UUID()
        #expect(throws: VocabularyEditError.missingWord) {
            try vocabulary.answer(wordID: missing, card: card(.learning, due: 60), log: log(missing, languageID, .again, before: .new))
        }
        #expect(vocabulary.revision == 0)
        #expect(try count(ReviewState.self, in: container) == 0)
        #expect(try count(ReviewLog.self, in: container) == 0)
    }
}
