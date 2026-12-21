import Foundation
import SwiftData
import Translate
import os

/// The reads and the write of the review (phase 3a, doors 1 and 2). The reads go through
/// `revision` like the J2's (`Vocabulary+List.swift`), so the queue, the counters and the J2
/// status refresh after any write; `answer` bumps it.
extension Vocabulary {
    /// Every word of `studyLanguageID` as the queue sees it (`ReviewQueue`), in no particular order;
    /// a word without a `ReviewState` has `card == nil` ("Nova", criterion 2). Read again only after a write.
    public func reviewItems(studyLanguageID: UUID) -> [ReviewItem] {
        let current = revision
        if let cached = reviewItemsCache[studyLanguageID], cached.revision == current { return cached.items }
        var descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.studyLanguageID == studyLanguageID })
        descriptor.relationshipKeyPathsForPrefetching = [\.review]
        do {
            let items = try context.fetch(descriptor).map {
                ReviewItem(id: $0.id, createdAt: $0.createdAt, card: $0.review.flatMap(ReviewCard.init))
            }
            reviewItemsCache[studyLanguageID] = (current, items)
            return items
        } catch {
            Self.reviewLogger.error("Reading the review items failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// Every answer given in `studyLanguageID`, oldest first (the limits of the day, "dia com
    /// revisão concluída", J5). Read again only after a write.
    public func reviewLogs(studyLanguageID: UUID) -> [ReviewLogRecord] {
        let current = revision
        if let cached = reviewLogsCache[studyLanguageID], cached.revision == current { return cached.logs }
        let descriptor = FetchDescriptor<ReviewLog>(
            predicate: #Predicate { $0.studyLanguageID == studyLanguageID },
            sortBy: [SortDescriptor(\.reviewedAt)]
        )
        do {
            let logs = try context.fetch(descriptor).compactMap(ReviewLogRecord.init)
            reviewLogsCache[studyLanguageID] = (current, logs)
            return logs
        } catch {
            Self.reviewLogger.error("Reading the review logs failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// The front and back of a card (criteria 5, 10, 11): the J2 copy of word `id` of
    /// `studyLanguageID`, with its contexts newest first; `nil` once the word was deleted (criterion 48).
    public func vocabularyWord(id: UUID, studyLanguageID: UUID) -> VocabularyWord? {
        words(studyLanguageID: studyLanguageID).first { $0.id == id }
    }

    /// Criterion 14 (AD-103): writes the answer to word `wordID` in one `save()` on its own
    /// `ModelContext`: `card` replaces its `ReviewState` (created on the first answer, door 1) and
    /// `log` becomes one new `ReviewLog` (door 2), stored with the word's study language. Bumps
    /// `revision` only on success. Criterion 16: a failed save is dropped with that context, so
    /// nothing changes on disk or in the main context, and the error is thrown. Throws
    /// `VocabularyError.notPersistent` for an in-memory store (criterion 48) and
    /// `VocabularyEditError.missingWord` when the word was deleted.
    public func answer(wordID: UUID, card: ReviewCard, log: ReviewLogRecord) throws {
        guard isPersistent else { throw VocabularyError.notPersistent }
        assert(log.wordID == wordID, "The log belongs to another word")
        assert(card.state != .new, "A card answered is never new")
        try write("Saving an answer") { scratch in
            var descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.id == wordID })
            descriptor.fetchLimit = 1
            guard let entry = try scratch.fetch(descriptor).first else { throw VocabularyEditError.missingWord }
            if let state = entry.review {
                state.apply(card)
            } else {
                // `#Unique(wordID)` would upsert; the word has none, so this inserts the first one.
                let state = ReviewState(
                    wordID: entry.id, state: card.state.rawValue, step: card.step, stability: card.stability,
                    difficulty: card.difficulty, due: card.due, lastReview: card.lastReview
                )
                scratch.insert(state)
                entry.review = state
            }
            let row = ReviewLog(
                studyLanguageID: entry.studyLanguageID,
                rating: log.rating.rawValue,
                stateBefore: log.stateBefore.rawValue,
                reviewedAt: log.reviewedAt,
                countsForDay: log.countsForDay,
                clearedQueue: log.clearedQueue,
                durationSeconds: log.durationSeconds
            )
            scratch.insert(row)
            row.word = entry
        }
    }

    private static let reviewLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "vocabulary"
    )
}

extension ReviewCard {
    /// Value copy of a stored `ReviewState`; `nil` for a `state` no version writes (0 or unknown),
    /// which then reads as "Nova".
    init?(_ stored: ReviewState) {
        guard let state = ReviewCardState(rawValue: stored.state), state != .new else { return nil }
        self.init(
            state: state, step: stored.step, stability: stored.stability, difficulty: stored.difficulty,
            due: stored.due, lastReview: stored.lastReview
        )
    }
}

extension ReviewLogRecord {
    /// Value copy of a stored `ReviewLog`; `nil` without its word or with a value no version writes.
    init?(_ stored: ReviewLog) {
        guard let wordID = stored.word?.id,
              let rating = ReviewRating(rawValue: stored.rating),
              let stateBefore = ReviewCardState(rawValue: stored.stateBefore)
        else { return nil }
        self.init(
            wordID: wordID, studyLanguageID: stored.studyLanguageID, rating: rating, stateBefore: stateBefore,
            reviewedAt: stored.reviewedAt, countsForDay: stored.countsForDay, clearedQueue: stored.clearedQueue,
            durationSeconds: stored.durationSeconds
        )
    }
}

extension ReviewState {
    /// Replaces every field with `card`'s; `wordID` and `word` stay.
    fileprivate func apply(_ card: ReviewCard) {
        state = card.state.rawValue
        step = card.step
        stability = card.stability
        difficulty = card.difficulty
        due = card.due
        lastReview = card.lastReview
    }
}
