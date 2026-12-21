import Foundation
import Lexicon
import Observation
import SwiftData
import Translate
import os

/// Value copy of a saved `WordEntry`, for the card (p2-salva) and the rules.
public struct SavedWord: Sendable, Equatable {
    public let id: UUID
    public let studyLanguageID: UUID
    public let key: String
    public let lemma: String
    public let partOfSpeech: PartOfSpeech?
    public let translation: String
    public let definition: String?
    public let explanation: String?
    /// "No vocabulário desde <dia mês>".
    public let createdAt: Date
    /// The sentences of its contexts, oldest first; the count is "<n> contextos".
    public let sentences: [String]

    init(_ entry: WordEntry) {
        id = entry.id
        studyLanguageID = entry.studyLanguageID
        key = entry.key
        lemma = entry.lemma
        // AD-102: a class picked in the J2 edit shows as P2 names it (phrasal → verb, expression → none).
        partOfSpeech = VocabularyClass(stored: entry.partOfSpeech, key: entry.key)?.cardPartOfSpeech
        translation = entry.translation
        definition = entry.definition
        explanation = entry.explanation
        createdAt = entry.createdAt
        sentences = entry.occurrences.sorted { $0.createdAt < $1.createdAt }.map(\.sentence)
    }

    public var contextCount: Int { sentences.count }

    /// Criterion 20 (AD-062, AD-067): a saved word without an explanation (the generation failed or
    /// the app quit) gets one generated again; `""`, removed by the author, never does.
    public var needsExplanation: Bool { explanation == nil }

    /// Criterion 22 (Q11): `sentence` is already one of its contexts, ignoring spaces at the ends.
    public func hasContext(_ sentence: String) -> Bool {
        let wanted = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
        return sentences.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines) == wanted }
    }
}

/// What "Salvar" writes (criterion 8): the lookup and what the card has when it is clicked.
public struct VocabularySave: Sendable {
    public let lookup: WordLookup
    /// Isolated translation of the word (criterion 6).
    public let translation: String
    /// The sentence translated on its own (Q13).
    public let sentenceTranslation: String
    /// The dictionary's first sense, when it arrived (S2).
    public let definition: String?
    /// The explanation only when its generation finished, else `nil` (AD-067).
    public let explanation: String?

    public init(
        lookup: WordLookup,
        translation: String,
        sentenceTranslation: String,
        definition: String? = nil,
        explanation: String? = nil
    ) {
        self.lookup = lookup
        self.translation = translation
        self.sentenceTranslation = sentenceTranslation
        self.definition = definition
        self.explanation = explanation
    }
}

public enum VocabularyError: Error, Equatable {
    /// The store is only in memory: nothing would survive a quit (AD-065, criterion 43).
    case notPersistent
    /// The lookup's study language is not in the store.
    case unknownStudyLanguage
}

/// The vocabulary (F5.1–F5.3, Shape 5): finds a saved word by its key and saves words with their
/// contexts. Must never "Perder vocabulário": it always fetches before inserting (`#Unique` would
/// upsert over the saved word) and saves before reporting success. It deletes only on the author's
/// confirmed request, through three paths: `deleteWord(id:)` and `deleteStudyLanguage(id:)` (each
/// behind its confirmation alert) and `apply(_:)`, which removes only the contexts the edit marked
/// (2b "Apagar sem confirmar").
@MainActor @Observable
public final class Vocabulary {
    /// Bumped after every successful save; views that read `savedKeys` refresh with it.
    public internal(set) var revision = 0

    /// Internal for the reads of `Vocabulary+List.swift`.
    @ObservationIgnored let context: ModelContext
    /// Internal for the writes of `Vocabulary+Edit.swift`, `Vocabulary+DeleteLanguage.swift` and
    /// `Vocabulary+Review.swift`.
    @ObservationIgnored let persist: (ModelContext) throws -> Void
    @ObservationIgnored private let now: () -> Date
    @ObservationIgnored private let persistent: Bool
    /// Keys per study language, read once and updated by `save`.
    @ObservationIgnored var keysCache: [UUID: Set<String>] = [:]
    /// The J2 words per study language, valid while `revision` is the one they were read at.
    @ObservationIgnored var wordsCache: [UUID: (revision: Int, words: [VocabularyWord])] = [:]
    /// The review queue's items per study language, valid while `revision` is the one they were read at.
    @ObservationIgnored var reviewItemsCache: [UUID: (revision: Int, items: [ReviewItem])] = [:]
    /// The answers per study language, valid while `revision` is the one they were read at.
    @ObservationIgnored var reviewLogsCache: [UUID: (revision: Int, logs: [ReviewLogRecord])] = [:]
    @ObservationIgnored private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "vocabulary"
    )

    public convenience init(container: ModelContainer) {
        self.init(
            container: container,
            isPersistent: container.configurations.contains { !$0.isStoredInMemoryOnly },
            save: { try $0.save() }
        )
    }

    /// Tests pass an in-memory container as persistent, a failing save or a fixed clock.
    init(
        container: ModelContainer,
        isPersistent: Bool,
        now: @escaping () -> Date = Date.init,
        save: @escaping (ModelContext) throws -> Void
    ) {
        self.context = container.mainContext
        self.persistent = isPersistent
        self.now = now
        self.persist = save
    }

    /// False when the store is only in memory (`HistoryStore.isPersistent`, AD-065).
    public var isPersistent: Bool { persistent }

    /// The saved word with `key` in the study language `studyLanguageID`, if any.
    public func word(key: String, studyLanguageID: UUID) -> SavedWord? {
        _ = revision
        return (try? fetchEntry(key: key, studyLanguageID: studyLanguageID)).flatMap { $0.map(SavedWord.init) }
    }

    /// O6 (2b criteria 49, 52): some word of `sentence` (its `targets`) is saved with `sentence` as a
    /// context, so "Salvar e concluir" from any word ends the onboarding and "Concluir" is enabled.
    public func hasSavedContext(_ sentence: String, targets: [WordTarget], studyLanguageID: UUID) -> Bool {
        _ = revision
        let keys = savedKeys(studyLanguageID: studyLanguageID)
        return targets.contains { target in
            keys.contains(target.key)
                && (word(key: target.key, studyLanguageID: studyLanguageID)?.hasContext(sentence) ?? false)
        }
    }

    /// Keys of every word saved in `studyLanguageID` (`SavedWordMarks`, criterion 28).
    public func savedKeys(studyLanguageID: UUID) -> Set<String> {
        _ = revision
        if let cached = keysCache[studyLanguageID] { return cached }
        var descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.studyLanguageID == studyLanguageID })
        descriptor.propertiesToFetch = [\.key]
        do {
            let keys = Set(try context.fetch(descriptor).map(\.key))
            keysCache[studyLanguageID] = keys
            return keys
        } catch {
            Self.logger.error("Reading the saved keys failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// "Salvar" and "Salva · adicionar este contexto" (criteria 8, 21): finds the word by the
    /// lookup's key in the lookup's study language, creates it if missing (lemma, class, translation,
    /// definition and explanation of this first save) and adds one `Occurrence`; an existing word
    /// keeps every field. Writes to disk before returning; a failed write undoes only what this save
    /// inserted and is thrown,
    /// so the card never shows a word that is not saved (AD-065).
    @discardableResult
    public func save(_ request: VocabularySave) throws -> SavedWord {
        guard persistent else { throw VocabularyError.notPersistent }
        let lookup = request.lookup
        let entry: WordEntry
        // Undoes what this save did, newest first (review F2).
        var undo: [() -> Void] = []
        do {
            if let existing = try fetchEntry(key: lookup.key, studyLanguageID: lookup.studyLanguageID) {
                entry = existing
            } else {
                guard let language = try fetchLanguage(lookup.studyLanguageID) else {
                    throw VocabularyError.unknownStudyLanguage
                }
                entry = WordEntry(
                    studyLanguageID: lookup.studyLanguageID,
                    key: lookup.key,
                    lemma: lookup.title,
                    partOfSpeech: lookup.partOfSpeech?.rawValue,
                    translation: request.translation,
                    definition: request.definition,
                    explanation: request.explanation,
                    createdAt: now()
                )
                context.insert(entry)
                entry.studyLanguage = language
                undo.append { [context] in
                    entry.studyLanguage = nil
                    context.delete(entry)
                }
            }
            let occurrence = Occurrence(
                sentence: lookup.sentence,
                sentenceTranslation: request.sentenceTranslation,
                form: lookup.target.form,
                formRange: lookup.formRange,
                origin: lookup.source.origin.rawValue,
                sourceAppName: lookup.source.appName,
                createdAt: lookup.date,
                imageData: Self.imageData(for: lookup)
            )
            context.insert(occurrence)
            occurrence.word = entry
            undo.append { [context] in
                occurrence.word = nil
                context.delete(occurrence)
            }
            try persist(context)
        } catch {
            Self.logger.error("Saving a word failed: \(String(describing: error), privacy: .public)")
            // Review F2: the main context is shared with `HistoryStore` and `StudyLanguages`, which
            // keep their own failed changes in it; only what this save inserted is undone (the
            // occurrence first, with its image, then a new word), never `rollback()`.
            undo.reversed().forEach { $0() }
            throw error
        }
        keysCache[lookup.studyLanguageID]?.insert(lookup.key)
        revision += 1
        return SavedWord(entry)
    }

    /// Criteria 17, 20 (AD-067): writes a finished explanation to the saved word with `key`, only
    /// when the word exists and has none yet (`nil`); a word removed or given an explanation since
    /// (or emptied by the author) is left as it is. Returns whether it wrote.
    @discardableResult
    public func saveExplanation(_ explanation: String, key: String, studyLanguageID: UUID) throws -> Bool {
        guard persistent, !explanation.isEmpty,
              let entry = try fetchEntry(key: key, studyLanguageID: studyLanguageID),
              entry.explanation == nil
        else { return false }
        entry.explanation = explanation
        do {
            try persist(context)
        } catch {
            Self.logger.error("Saving an explanation failed: \(String(describing: error), privacy: .public)")
            // Review F2: only this change is undone, not the shared context's other pending changes.
            entry.explanation = nil
            throw error
        }
        revision += 1
        return true
    }

    /// Door 3 (criteria 33, 34): the reduced capture of a lookup from P4; `nil` for P1 and J4. A
    /// capture that cannot be encoded saves the context without it.
    private static func imageData(for lookup: WordLookup) -> Data? {
        guard let image = lookup.image else { return nil }
        let data = CaptureImageReduction.png(from: image)
        if data == nil { logger.error("Reducing the capture failed; the context is saved without it") }
        return data
    }

    // MARK: Fetching

    private func fetchEntry(key: String, studyLanguageID: UUID) throws -> WordEntry? {
        var descriptor = FetchDescriptor<WordEntry>(
            predicate: #Predicate { $0.studyLanguageID == studyLanguageID && $0.key == key }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    private func fetchLanguage(_ id: UUID) throws -> StudyLanguage? {
        var descriptor = FetchDescriptor<StudyLanguage>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }
}
