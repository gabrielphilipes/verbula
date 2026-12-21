import Foundation
import SwiftData
import Translate
import os

/// A6 "Apagar todos os dados" (phase 3b S4, criteria 19, 20, 23; AD-129): the only path that deletes
/// every word and every history record. Must never "Apagar sem confirmar": only the confirmed
/// "Apagar tudo" of the `a6-c` alert calls it (`EraseConfirmation`).
@MainActor
public enum StoreEraser {
    /// Deletes every `WordEntry` (the cascade takes its contexts with their external images, its
    /// `ReviewState` and its `ReviewLog`s) and every `TranslationRecord`, in a `ModelContext` of its
    /// own with one `save()` (AD-103): when it fails that context is dropped, nothing changes on disk
    /// nor in the main context, and the error is thrown (criterion 23). Every `StudyLanguage`
    /// (archived too) and every `UserDefaults` key stay (Q4, AD-129).
    ///
    /// After the save: `vocabulary.revision` goes up and its caches are emptied, so no word stays
    /// underlined in P1, P4 or J4 (H1) and every counter reads the empty store; `history` reads the
    /// store again, so J4 shows its empty state (criterion 20). The file still holds the deleted text
    /// in free pages until `StoreCompactor` runs (criterion 20b).
    public static func eraseAll(vocabulary: Vocabulary, history: HistoryStore) throws {
        let scratch = ModelContext(vocabulary.context.container)
        scratch.autosaveEnabled = false
        do {
            // Every row is read before any is deleted, so the cascade finds them loaded; rows the
            // cascade would miss (a context, state or answer whose word was never set) go too.
            let words = try scratch.fetch(FetchDescriptor<WordEntry>())
            let occurrences = try scratch.fetch(FetchDescriptor<Occurrence>())
            let states = try scratch.fetch(FetchDescriptor<ReviewState>())
            let logs = try scratch.fetch(FetchDescriptor<ReviewLog>())
            let records = try scratch.fetch(FetchDescriptor<TranslationRecord>())
            words.forEach(scratch.delete)
            occurrences.forEach(scratch.delete)
            states.forEach(scratch.delete)
            logs.forEach(scratch.delete)
            records.forEach(scratch.delete)
            try vocabulary.persist(scratch)
        } catch {
            logger.error("Erasing all data failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        vocabulary.keysCache = [:]
        vocabulary.wordsCache = [:]
        vocabulary.reviewItemsCache = [:]
        vocabulary.reviewLogsCache = [:]
        vocabulary.revision += 1
        history.reload()
    }

    private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "data"
    )
}
