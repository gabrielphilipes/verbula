import Foundation
import SwiftData
import Translate
import os

/// Why "Apagar de vez" refused to delete a study language (2b criteria 36, 39).
public enum StudyLanguageDeletionError: Error, Equatable {
    /// It is the only language of its native's list, or it is archived (AD-068).
    case notDeletable
    /// The row is not in the store.
    case unknownStudyLanguage
}

/// A2's "Apagar de vez" (2b S5, AD-068): the only path that deletes a `StudyLanguage` row.
extension Vocabulary {
    /// 2b criteria 39, 42-44: deletes the study language `id` (one (native, study) pair) with its
    /// words, their contexts and the contexts' images; `TranslationRecord`s, the other languages and
    /// the pairs of the same study language with another native stay. Then `languages` reads the rows
    /// again and, when it was the active one, activates the first of its native's list (AD-053).
    ///
    /// The delete runs in its own `ModelContext` on the same container, so a failed save is undone by
    /// dropping that context: the shared main context, with whatever other pending changes it holds
    /// (`StudyLanguages`, `HistoryStore`), is never rolled back. The error is thrown and nothing changes.
    public func deleteStudyLanguage(id: UUID, languages: StudyLanguages) throws {
        guard languages.canDelete(id) else { throw StudyLanguageDeletionError.notDeletable }
        let scratch = ModelContext(context.container)
        scratch.autosaveEnabled = false
        do {
            var languageDescriptor = FetchDescriptor<StudyLanguage>(predicate: #Predicate { $0.id == id })
            languageDescriptor.fetchLimit = 1
            guard let language = try scratch.fetch(languageDescriptor).first else {
                throw StudyLanguageDeletionError.unknownStudyLanguage
            }
            // Every word saved in this language, also one whose relationship was never set; the
            // cascade (`WordEntry.occurrences`) takes their contexts and the external image files.
            let words = try scratch.fetch(FetchDescriptor<WordEntry>(predicate: #Predicate { $0.studyLanguageID == id }))
            for word in words { scratch.delete(word) }
            scratch.delete(language)
            try persist(scratch)
        } catch {
            Self.deletionLogger.error("Deleting a study language failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        keysCache[id] = nil
        wordsCache[id] = nil
        revision += 1
        languages.didDelete(id)
    }

    private static let deletionLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "vocabulary"
    )
}
