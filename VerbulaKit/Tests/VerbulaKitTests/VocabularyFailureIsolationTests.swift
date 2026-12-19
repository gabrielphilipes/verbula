import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

/// After the 2b merge (AD-065, AD-103, AD-068): every failed write of `Vocabulary`, both the one
/// that undoes its own inserts in the main context (`save`) and the ones in their own context
/// (`apply`, `deleteWord`, `deleteStudyLanguage`), leaves the main context's unrelated pending
/// changes as they were, and they still reach the disk afterwards.
@MainActor
@Suite("Failed vocabulary writes keep the main context's other pending changes (2b)")
struct VocabularyFailureIsolationTests {
    struct Failure: Error {}

    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    let store = TestDefaults()

    @Test func everyFailedWriteKeepsThePendingChanges() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let context = container.mainContext
        let languages = StudyLanguages(container: container, defaults: store.defaults) { .now }
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        let englishRow = try #require(try context.fetch(FetchDescriptor<StudyLanguage>()).first { $0.id == english.id })

        // One saved word with two contexts.
        let entry = WordEntry(
            studyLanguageID: english.id, key: "backlog", lemma: "backlog", partOfSpeech: "noun",
            translation: "acúmulo", definition: nil, explanation: "Old.", createdAt: .now
        )
        context.insert(entry)
        entry.studyLanguage = englishRow
        for index in 0..<2 {
            let occurrence = Occurrence(
                sentence: "The backlog \(index).", sentenceTranslation: "O acúmulo.", form: "backlog",
                formRange: [4, 7], origin: "typed", sourceAppName: nil, createdAt: .now
            )
            context.insert(occurrence)
            occurrence.word = entry
        }
        try context.save()

        var fail = true
        let vocabulary = Vocabulary(container: container, isPersistent: true) { scratch in
            if fail { throw Failure() }
            try scratch.save()
        }

        // Unrelated changes of other parts of the app (HistoryStore, StudyLanguages), not yet saved.
        let record = TranslationRecord(
            sourceText: "pending", translatedText: "pendente", sourceLanguage: "en",
            targetLanguage: "pt-BR", origin: "typed", sourceAppName: nil, createdAt: .now
        )
        context.insert(record)
        let french = StudyLanguage(nativeLanguage: "en", studyLanguage: "fr", createdAt: .now)
        context.insert(french)
        let archived = Date(timeIntervalSince1970: 1)
        englishRow.archivedAt = archived

        func expectPendingIntact() {
            #expect(context.hasChanges)
            let inserted = context.insertedModelsArray
            #expect(inserted.contains { ($0 as? TranslationRecord)?.id == record.id })
            #expect(inserted.contains { ($0 as? StudyLanguage)?.id == french.id })
            #expect(englishRow.archivedAt == archived)
        }

        // save: undoes only what it inserted.
        let text = "The rollout slipped."
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == "rollout" })
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: .now
        ))
        #expect(throws: Failure.self) {
            try vocabulary.save(VocabularySave(lookup: lookup, translation: "lançamento", sentenceTranslation: "x"))
        }
        expectPendingIntact()

        // apply: its own context is dropped.
        let shown = try #require(vocabulary.words(studyLanguageID: english.id).first { $0.id == entry.id })
        var edit = WordEdit(shown)
        edit.lemma = "Backlog"
        edit.toggleRemoval(of: shown.contexts[0].id)
        #expect(throws: Failure.self) { try vocabulary.apply(edit) }
        expectPendingIntact()

        // deleteWord.
        #expect(throws: Failure.self) { try vocabulary.deleteWord(id: entry.id) }
        expectPendingIntact()

        // deleteStudyLanguage.
        #expect(throws: Failure.self) { try vocabulary.deleteStudyLanguage(id: spanish.id, languages: languages) }
        expectPendingIntact()

        // Nothing of the failed writes reached the store; the pending changes still save.
        fail = false
        try context.save()
        let fresh = ModelContext(container)
        #expect(try fresh.fetchCount(FetchDescriptor<TranslationRecord>()) == 1)
        #expect(try fresh.fetchCount(FetchDescriptor<StudyLanguage>()) == 3)
        #expect(try fresh.fetchCount(FetchDescriptor<WordEntry>()) == 1)
        #expect(try fresh.fetchCount(FetchDescriptor<Occurrence>()) == 2)
        let word = try #require(try fresh.fetch(FetchDescriptor<WordEntry>()).first)
        #expect(word.lemma == "backlog")
        #expect(try fresh.fetch(FetchDescriptor<StudyLanguage>()).first { $0.id == english.id }?.archivedAt == archived)
    }
}
