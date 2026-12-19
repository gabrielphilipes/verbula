import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("J2 edit: the draft and Vocabulary.apply (2b criteria 21-28)")
struct WordEditTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    static let created = Date(timeIntervalSince1970: 1_700_000_000)
    static let day: TimeInterval = 86_400

    let container: ModelContainer
    let english: StudyLanguage

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        try container.mainContext.save()
    }

    private func vocabulary(save: @escaping (ModelContext) throws -> Void = { try $0.save() }) -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, save: save)
    }

    /// A saved word with `contexts` contexts, one day apart (the first is the oldest).
    @discardableResult
    private func insert(
        key: String, lemma: String? = nil, partOfSpeech: String? = nil, translation: String = "t",
        definition: String? = "a definition", explanation: String? = nil, contexts: Int = 1
    ) throws -> WordEntry {
        let context = container.mainContext
        let entry = WordEntry(
            studyLanguageID: english.id, key: key, lemma: lemma ?? key, partOfSpeech: partOfSpeech,
            translation: translation, definition: definition, explanation: explanation, createdAt: Self.created
        )
        context.insert(entry)
        entry.studyLanguage = english
        for index in 0..<contexts {
            let occurrence = Occurrence(
                sentence: "Sentence \(index) with \(key).", sentenceTranslation: "Frase \(index).", form: key,
                formRange: [0, 3], origin: "typed", sourceAppName: nil,
                createdAt: Self.created.addingTimeInterval(Double(index) * Self.day)
            )
            context.insert(occurrence)
            occurrence.word = entry
        }
        try context.save()
        return entry
    }

    private func shown(_ vocabulary: Vocabulary, _ id: UUID) throws -> VocabularyWord {
        try #require(vocabulary.words(studyLanguageID: english.id).first { $0.id == id })
    }

    /// The stored row, read in a fresh context so nothing cached in the main one hides the disk.
    private func stored(_ id: UUID) throws -> WordEntry {
        let fresh = ModelContext(container)
        return try #require(try fresh.fetch(FetchDescriptor<WordEntry>(predicate: #Predicate { $0.id == id })).first)
    }

    private func counts() throws -> (words: Int, occurrences: Int) {
        let fresh = ModelContext(container)
        return (try fresh.fetchCount(FetchDescriptor<WordEntry>()), try fresh.fetchCount(FetchDescriptor<Occurrence>()))
    }

    // MARK: The draft

    // Criterion 21
    @Test func emptyLemmaOrTranslationCannotBeSaved() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        #expect(edit.canSave)
        edit.lemma = "   "
        #expect(!edit.canSave)
        edit.lemma = "backlog"
        edit.translation = " \n"
        #expect(!edit.canSave)
        #expect(throws: VocabularyEditError.invalidDraft) { try vocabulary.apply(edit) }
        #expect(try stored(entry.id).translation == "t")
    }

    // Criterion 25 (AD-072): the trash marks and unmarks; the last unmarked context is locked.
    @Test func trashMarksAndTheLastContextIsLocked() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog", contexts: 3)
        let single = try insert(key: "outage")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        let ids = edit.original.contexts.map(\.id)
        edit.toggleRemoval(of: ids[0])
        #expect(edit.isRemoved(ids[0]))
        edit.toggleRemoval(of: ids[0])
        #expect(!edit.isRemoved(ids[0]))
        edit.toggleRemoval(of: ids[0])
        edit.toggleRemoval(of: ids[1])
        #expect(edit.keptContextCount == 1)
        #expect(!edit.canToggleRemoval(of: ids[2]))
        edit.toggleRemoval(of: ids[2])
        #expect(!edit.isRemoved(ids[2]))
        // A marked one can always be unmarked.
        #expect(edit.canToggleRemoval(of: ids[1]))
        // A single context is locked from the start.
        let only = WordEdit(try shown(vocabulary, single.id))
        #expect(!only.canToggleRemoval(of: only.original.contexts[0].id))
    }

    // Criteria 26, 27 and Must never "Apagar sem confirmar": a dropped draft writes nothing.
    @Test func droppedDraftChangesNothing() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog", explanation: "Old.", contexts: 2)
        let revision = vocabulary.revision
        var edit = WordEdit(try shown(vocabulary, entry.id))
        edit.lemma = "Backlog"
        edit.translation = "pendências"
        edit.explanation = ""
        edit.toggleRemoval(of: edit.original.contexts[0].id)
        _ = edit
        #expect(try counts() == (1, 2))
        #expect(vocabulary.revision == revision)
        let row = try stored(entry.id)
        #expect(row.lemma == "backlog")
        #expect(row.explanation == "Old.")
    }

    // MARK: Vocabulary.apply

    // Criterion 22: one save; trimmed fields; key, definition, createdAt and other contexts kept.
    @Test func applyWritesTheFieldsInOneSave() throws {
        var saves = 0
        let vocabulary = vocabulary(save: { saves += 1; try $0.save() })
        let entry = try insert(key: "backlog", partOfSpeech: "noun", translation: "acúmulo", explanation: "Old.", contexts: 3)
        let before = try shown(vocabulary, entry.id)
        let revision = vocabulary.revision
        var edit = WordEdit(before)
        edit.lemma = "  Backlog "
        edit.wordClass = .partOfSpeech(.adjective)
        edit.translation = " pendências\n"
        let removedID = before.contexts[1].id
        edit.toggleRemoval(of: removedID)
        try vocabulary.apply(edit)

        #expect(saves == 1)
        #expect(vocabulary.revision == revision + 1)
        let row = try stored(entry.id)
        #expect(row.key == "backlog")
        #expect(row.lemma == "Backlog")
        #expect(row.partOfSpeech == "adjective")
        #expect(row.translation == "pendências")
        #expect(row.definition == "a definition")
        #expect(row.explanation == "Old.")
        #expect(row.createdAt == Self.created)
        // The main context (the J2) shows the new values and the kept contexts untouched.
        let after = try shown(vocabulary, entry.id)
        #expect(after.lemma == "Backlog")
        #expect(after.translation == "pendências")
        #expect(after.wordClass == .partOfSpeech(.adjective))
        #expect(after.contexts == before.contexts.filter { $0.id != removedID })
        #expect(try counts() == (1, 2))
    }

    // Must never "Apagar sem confirmar": no marked context, nothing removed.
    @Test func applyWithoutMarksRemovesNoContext() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog", contexts: 3)
        var edit = WordEdit(try shown(vocabulary, entry.id))
        edit.translation = "pendências"
        try vocabulary.apply(edit)
        #expect(try counts() == (1, 3))
    }

    // Criterion 22 (door 2, AD-067): the key never follows the lemma.
    @Test func editedLemmaKeepsTheKeyAndTheGrouping() throws {
        let vocabulary = vocabulary()
        let figure = try insert(key: "figure out", partOfSpeech: "verb")
        let other = try insert(key: "work out", partOfSpeech: "verb")
        var edit = WordEdit(try shown(vocabulary, figure.id))
        edit.lemma = "Figure out"
        try vocabulary.apply(edit)
        #expect(try stored(figure.id).key == "figure out")

        // "figured out" clicked later in P1 adds its context to the same word.
        let text = "She finally figured out the bug."
        let utf16 = text as NSString
        let target = WordTarget(
            ranges: [utf16.range(of: "figured"), utf16.range(of: "out")], form: "figured out", title: "figure out",
            partOfSpeech: .verb, key: "figure out", sentenceRange: NSRange(location: 0, length: utf16.length), kind: .phrasal
        )
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: .now
        ))
        let saved = try vocabulary.save(VocabularySave(lookup: lookup, translation: "x", sentenceTranslation: "y"))
        #expect(saved.id == figure.id)
        #expect(saved.lemma == "Figure out")
        #expect(saved.contextCount == 2)

        // Editing a lemma into another saved word's lemma joins nothing.
        var clash = WordEdit(try shown(vocabulary, other.id))
        clash.lemma = "Figure out"
        try vocabulary.apply(clash)
        #expect(try counts().words == 2)
        #expect(try stored(other.id).key == "work out")
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["figure out", "work out"])
    }

    // Criterion 23 (door 1): an emptied explanation is "" and is never generated again.
    @Test func emptiedExplanationIsRemovedForGood() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog", explanation: "Usado no trabalho.")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        #expect(edit.explanation == "Usado no trabalho.")
        edit.explanation = "  \n"
        try vocabulary.apply(edit)
        #expect(try stored(entry.id).explanation == "")
        #expect(try shown(vocabulary, entry.id).shownExplanation == nil)
        let saved = try #require(vocabulary.word(key: "backlog", studyLanguageID: english.id))
        #expect(!saved.needsExplanation)
        #expect(try !vocabulary.saveExplanation("Gerada.", key: "backlog", studyLanguageID: english.id))
        #expect(try stored(entry.id).explanation == "")
    }

    // Criterion 24: a generation that ends during the edit stays when the field was not touched.
    @Test func untouchedFieldKeepsTheExplanationGeneratedMeanwhile() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        #expect(edit.explanation == "")
        #expect(try vocabulary.saveExplanation("Gerada.", key: "backlog", studyLanguageID: english.id))
        edit.translation = "pendências"
        try vocabulary.apply(edit)
        #expect(try stored(entry.id).explanation == "Gerada.")
        // Unchanged and never generated: still nil, so P2 generates it again (AD-062).
        let other = try insert(key: "outage")
        try vocabulary.apply(WordEdit(try shown(vocabulary, other.id)))
        #expect(try stored(other.id).explanation == nil)
    }

    // Criterion 24: the author's explanation wins over a generation that ends later.
    @Test func authorsExplanationWinsOverALaterGeneration() throws {
        let vocabulary = vocabulary()
        let entry = try insert(key: "backlog")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        edit.explanation = "Minha explicação."
        try vocabulary.apply(edit)
        #expect(try !vocabulary.saveExplanation("Gerada.", key: "backlog", studyLanguageID: english.id))
        #expect(try stored(entry.id).explanation == "Minha explicação.")
    }

    // Criterion 20 (AD-094, AD-102): every class round-trips; P2 names them with the 2a classes.
    @Test func classesRoundTripAndShowInTheCard() throws {
        let vocabulary = vocabulary()
        let deploy = try insert(key: "deploy", partOfSpeech: "verb")
        let figure = try insert(key: "figure out", partOfSpeech: "verb")

        func pick(_ wordClass: VocabularyClass?, on entry: WordEntry) throws -> (stored: String?, shown: VocabularyClass?, card: PartOfSpeech?) {
            var edit = WordEdit(try shown(vocabulary, entry.id))
            edit.wordClass = wordClass
            try vocabulary.apply(edit)
            let row = try stored(entry.id)
            let card = vocabulary.word(key: row.key, studyLanguageID: english.id)?.partOfSpeech
            return (row.partOfSpeech, try shown(vocabulary, entry.id).wordClass, card)
        }

        #expect(try pick(.phrasalVerb, on: deploy) == ("phrasalVerb", .phrasalVerb, .verb))
        #expect(try pick(.expression, on: deploy) == ("expression", .expression, nil))
        #expect(try pick(nil, on: deploy) == (nil, nil, nil))
        #expect(try pick(.partOfSpeech(.verb), on: deploy) == ("verb", .partOfSpeech(.verb), .verb))
        // "verbo" on a key with a space is not read back as "phrasal verb".
        #expect(try pick(.partOfSpeech(.verb), on: figure) == ("plainVerb", .partOfSpeech(.verb), .verb))
        #expect(try pick(.phrasalVerb, on: figure) == ("phrasalVerb", .phrasalVerb, .verb))
        for wordClass in VocabularyClass.all {
            #expect(try pick(wordClass, on: deploy).shown == wordClass)
            #expect(try pick(wordClass, on: figure).shown == wordClass)
        }
    }

    // AD-102: an untouched class keeps the value the 2a save wrote.
    @Test func untouchedClassKeepsTheStoredValue() throws {
        let vocabulary = vocabulary()
        let figure = try insert(key: "figure out", partOfSpeech: "verb")
        var edit = WordEdit(try shown(vocabulary, figure.id))
        #expect(edit.wordClass == .phrasalVerb)
        edit.translation = "descobrir"
        try vocabulary.apply(edit)
        #expect(try stored(figure.id).partOfSpeech == "verb")
    }

    // Criterion 28: a failed save changes nothing, keeps the main context's other pending changes
    // and the retry saves.
    @Test func failedApplyChangesNothingAndKeepsOtherPendingChanges() throws {
        var fail = true
        let vocabulary = vocabulary(save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        let entry = try insert(key: "backlog", explanation: "Old.", contexts: 2)
        let before = try shown(vocabulary, entry.id)
        // Unrelated changes the main context holds unsaved (StudyLanguages, HistoryStore).
        let pendingLanguage = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "fr", createdAt: .now)
        container.mainContext.insert(pendingLanguage)
        let pendingRecord = TranslationRecord(
            sourceText: "Hello", translatedText: "Olá", sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: "typed", sourceAppName: nil, createdAt: .now
        )
        container.mainContext.insert(pendingRecord)
        english.archivedAt = Self.created

        let revision = vocabulary.revision
        var edit = WordEdit(before)
        edit.lemma = "Backlog"
        edit.explanation = ""
        edit.toggleRemoval(of: before.contexts[0].id)
        #expect(throws: CocoaError.self) { try vocabulary.apply(edit) }

        #expect(vocabulary.revision == revision)
        #expect(try shown(vocabulary, entry.id) == before)
        #expect(container.mainContext.insertedModelsArray.count == 2)
        #expect(english.archivedAt == Self.created)
        #expect(container.mainContext.hasChanges)
        let row = try stored(entry.id)
        #expect(row.lemma == "backlog")
        #expect(row.explanation == "Old.")
        #expect(try counts() == (1, 2))

        // The draft is kept by the view; the retry writes it.
        fail = false
        try vocabulary.apply(edit)
        #expect(try stored(entry.id).lemma == "Backlog")
        #expect(try counts() == (1, 1))
        #expect(english.archivedAt == Self.created)
        #expect(container.mainContext.insertedModelsArray.count == 2)
    }

    // The store only in memory: nothing pretends to save (AD-065).
    @Test func memoryStoreDoesNotApply() throws {
        let vocabulary = Vocabulary(container: container, isPersistent: false, save: { try $0.save() })
        let entry = try insert(key: "backlog")
        var edit = WordEdit(try shown(vocabulary, entry.id))
        edit.lemma = "Backlog"
        #expect(throws: VocabularyError.notPersistent) { try vocabulary.apply(edit) }
    }
}
