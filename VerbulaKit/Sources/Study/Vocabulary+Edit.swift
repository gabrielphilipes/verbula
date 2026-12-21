import Foundation
import SwiftData
import Translate
import os

/// Why "Salvar" of the edit or "Apagar" did not change the store.
public enum VocabularyEditError: Error, Equatable {
    /// The word is no longer in the store.
    case missingWord
    /// The draft cannot be saved: an empty lemma or translation, or no context left (criteria 21, 25).
    case invalidDraft
}

/// The writes of the J2 (2b S3, S4, AD-103): "Salvar" of the edit and "Apagar" of a word. Each runs in its
/// own `ModelContext` on the same container and saves once, so a failed save is dropped with that
/// context and never rolls back the main context's other pending changes (StudyLanguages,
/// HistoryStore); the main context sees the change only after it reached the disk. Every success
/// bumps `revision` (AD-095).
extension Vocabulary {
    /// "Salvar" (criteria 22-25): writes in one `save()` the lemma, the class and the translation
    /// without spaces at the ends, the explanation only when its field changed (`""` when emptied,
    /// never generated again) and the removal of the marked contexts. The key, the definition, the
    /// creation date and the other contexts never change (door 2); the removed contexts' images
    /// leave the disk with them (criterion 32). A failure leaves the store and the main context as
    /// they were and is thrown (criterion 28).
    public func apply(_ edit: WordEdit) throws {
        guard isPersistent else { throw VocabularyError.notPersistent }
        guard edit.canSave, edit.keptContextCount > 0 else { throw VocabularyEditError.invalidDraft }
        try write("Saving an edit") { scratch in
            let entry = try Self.entry(edit.wordID, in: scratch)
            let removed = entry.occurrences.filter { edit.isRemoved($0.id) }
            guard removed.count < entry.occurrences.count else { throw VocabularyEditError.invalidDraft }
            entry.lemma = edit.trimmedLemma
            if edit.classChanged {
                entry.partOfSpeech = edit.wordClass?.storedValue(key: entry.key)
            }
            entry.translation = edit.trimmedTranslation
            if edit.explanationChanged {
                entry.explanation = edit.trimmedExplanation
            }
            removed.forEach(scratch.delete)
        }
    }

    /// "Apagar" of the alert (criteria 31-33): deletes the word and, by the cascade, its contexts
    /// and their images; nothing else. P1 stops marking it and an open P2 shows it unsaved at the
    /// next read. A failure keeps the word and is thrown (criterion 34).
    // TODO: issue #12 — a failed delete then a retry of a reviewed word crashes SwiftData
    public func deleteWord(id: UUID) throws {
        guard isPersistent else { throw VocabularyError.notPersistent }
        var studyLanguageID: UUID?
        try write("Deleting a word") { scratch in
            let entry = try Self.entry(id, in: scratch)
            studyLanguageID = entry.studyLanguageID
            scratch.delete(entry)
        }
        if let studyLanguageID { keysCache[studyLanguageID] = nil }
    }

    // MARK: Writing

    /// Runs `change` in a new context and saves it with `persist`; bumps `revision` on success.
    /// Internal for `answer` (`Vocabulary+Review.swift`).
    func write(_ what: String, _ change: (ModelContext) throws -> Void) throws {
        let scratch = ModelContext(context.container)
        scratch.autosaveEnabled = false
        do {
            try change(scratch)
            try persist(scratch)
        } catch {
            Self.editLogger.error("\(what, privacy: .public) failed: \(String(describing: error), privacy: .public)")
            throw error
        }
        revision += 1
    }

    private static func entry(_ id: UUID, in context: ModelContext) throws -> WordEntry {
        var descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        guard let entry = try context.fetch(descriptor).first else { throw VocabularyEditError.missingWord }
        return entry
    }

    private static let editLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "vocabulary"
    )
}
