import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Lexicon
@testable import Study
@testable import Translate

@MainActor
@Suite("J2 delete a word: Vocabulary.deleteWord and the images on disk (2b criteria 24, 31-34)")
struct WordDeleteTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    /// A word with its contexts; `images` of them get a distinct 300 KB capture (stored outside the
    /// database, door 3).
    @discardableResult
    private static func insert(
        _ key: String, into language: StudyLanguage, context: ModelContext, contexts: Int = 1, images: Int = 0
    ) -> WordEntry {
        let entry = WordEntry(
            studyLanguageID: language.id, key: key, lemma: key, partOfSpeech: nil, translation: "t",
            definition: nil, explanation: nil, createdAt: .now
        )
        context.insert(entry)
        entry.studyLanguage = language
        for index in 0..<contexts {
            let image = index < images ? Data((0..<300_000).map { _ in UInt8.random(in: 0...255) }) : nil
            let occurrence = Occurrence(
                sentence: "\(key) \(index).", sentenceTranslation: "x", form: key, formRange: [0, 1], origin: "capture",
                sourceAppName: nil, createdAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(index)), imageData: image
            )
            context.insert(occurrence)
            occurrence.word = entry
        }
        return entry
    }

    private static func record(_ text: String, context: ModelContext) {
        context.insert(TranslationRecord(
            sourceText: text, translatedText: text, sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: "typed", sourceAppName: nil, createdAt: .now
        ))
    }

    private static func counts(_ container: ModelContainer) throws -> [Int] {
        let fresh = ModelContext(container)
        return [
            try fresh.fetchCount(FetchDescriptor<WordEntry>()),
            try fresh.fetchCount(FetchDescriptor<Occurrence>()),
            try fresh.fetchCount(FetchDescriptor<TranslationRecord>()),
            try fresh.fetchCount(FetchDescriptor<StudyLanguage>()),
        ]
    }

    /// Files SwiftData keeps outside the database (`.<store>_SUPPORT/_EXTERNAL_DATA`).
    private static func externalFiles(in folder: URL) -> [String] {
        let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return all.filter { $0.path.contains("_EXTERNAL_DATA") && !$0.hasDirectoryPath }.map(\.lastPathComponent).sorted()
    }

    // Criteria 31, 33 and Must never "Apagar além do pedido": only that word and its contexts go.
    @Test func deleteRemovesOnlyThatWord() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let context = container.mainContext
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        let spanish = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: .now)
        let englishFromSpanish = StudyLanguage(nativeLanguage: "es", studyLanguage: "en", createdAt: .now)
        [english, spanish, englishFromSpanish].forEach(context.insert)
        let backlog = Self.insert("backlog", into: english, context: context, contexts: 3)
        Self.insert("deploy", into: english, context: context, contexts: 2)
        Self.insert("backlog", into: spanish, context: context, contexts: 1)
        Self.insert("backlog", into: englishFromSpanish, context: context, contexts: 2)
        Self.record("The backlog grew.", context: context)
        Self.record("Deploy it.", context: context)
        try context.save()
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
        let deployBefore = try #require(vocabulary.words(studyLanguageID: english.id).first { $0.key == "deploy" })
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog", "deploy"])
        #expect(try Self.counts(container) == [4, 8, 2, 3])
        let revision = vocabulary.revision

        try vocabulary.deleteWord(id: backlog.id)

        #expect(vocabulary.revision == revision + 1)
        #expect(try Self.counts(container) == [3, 5, 2, 3])
        // The J2, the count, P1's marks and P2 see it gone.
        #expect(vocabulary.words(studyLanguageID: english.id).map(\.key) == ["deploy"])
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 1)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["deploy"])
        #expect(vocabulary.word(key: "backlog", studyLanguageID: english.id) == nil)
        // The other words keep every context.
        #expect(vocabulary.words(studyLanguageID: english.id).first == deployBefore)
        #expect(vocabulary.words(studyLanguageID: spanish.id).map(\.contexts.count) == [1])
        #expect(vocabulary.words(studyLanguageID: englishFromSpanish.id).map(\.contexts.count) == [2])
        #expect(vocabulary.savedKeys(studyLanguageID: spanish.id) == ["backlog"])
    }

    // Criteria 24, 31: a word deleted before its explanation finished gets nothing and nothing
    // fails; saving it again in P2 creates it anew.
    @Test func deletedWordIsSavedAgainFromTheCard() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        try container.mainContext.save()
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
        let text = "The backlog grew."
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == "backlog" })
        let lookup = try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: english.id, source: .typed, date: .now
        ))
        let request = VocabularySave(lookup: lookup, translation: "acúmulo", sentenceTranslation: "O acúmulo cresceu.")
        let first = try vocabulary.save(request)
        try vocabulary.deleteWord(id: first.id)
        #expect(try !vocabulary.saveExplanation("Gerada.", key: "backlog", studyLanguageID: english.id))
        #expect(vocabulary.savedKeys(studyLanguageID: english.id).isEmpty)

        let again = try vocabulary.save(request)
        #expect(again.id != first.id)
        #expect(again.contextCount == 1)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog"])
        #expect(try Self.counts(container) == [1, 1, 0, 1])
    }

    @Test func missingWordIsReported() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
        let revision = vocabulary.revision
        #expect(throws: VocabularyEditError.missingWord) { try vocabulary.deleteWord(id: UUID()) }
        #expect(vocabulary.revision == revision)
    }

    // Criterion 34 (AD-103): a failed save keeps the word and the main context's other pending
    // changes; the retry deletes.
    @Test func failedDeleteKeepsTheWordAndOtherPendingChanges() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let context = container.mainContext
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        context.insert(english)
        let backlog = Self.insert("backlog", into: english, context: context, contexts: 2)
        try context.save()
        var fail = true
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { context in
            if fail { throw CocoaError(.fileWriteUnknown) }
            try context.save()
        })
        let before = vocabulary.words(studyLanguageID: english.id)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog"])
        // Unrelated changes the main context holds unsaved (StudyLanguages, HistoryStore).
        context.insert(StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "fr", createdAt: .now))
        Self.record("Hello", context: context)
        english.archivedAt = Date(timeIntervalSince1970: 1)
        let revision = vocabulary.revision

        #expect(throws: CocoaError.self) { try vocabulary.deleteWord(id: backlog.id) }

        #expect(vocabulary.revision == revision)
        #expect(vocabulary.words(studyLanguageID: english.id) == before)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog"])
        #expect(try Self.counts(container) == [1, 2, 0, 1])
        #expect(context.insertedModelsArray.count == 2)
        #expect(english.archivedAt == Date(timeIntervalSince1970: 1))

        fail = false
        try vocabulary.deleteWord(id: backlog.id)
        #expect(try Self.counts(container) == [0, 0, 0, 1])
        #expect(context.insertedModelsArray.count == 2)
        #expect(english.archivedAt == Date(timeIntervalSince1970: 1))
    }

    @Test func memoryStoreDoesNotDelete() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        let backlog = Self.insert("backlog", into: english, context: container.mainContext)
        try container.mainContext.save()
        let vocabulary = Vocabulary(container: container, isPersistent: false, save: { try $0.save() })
        #expect(throws: VocabularyError.notPersistent) { try vocabulary.deleteWord(id: backlog.id) }
        #expect(try Self.counts(container) == [1, 1, 0, 1])
    }

    // Criterion 32 and Must never "Imagem órfã", with a store on disk: a context removed in the
    // edit and a deleted word leave no image file behind; the other word's image stays.
    @Test func removedContextsLeaveNoImageOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "verbula-2b-delete-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: HistoryStoreLocation.fileName)
        let container = try HistoryStoreLocation.makeContainer(url: url)
        let context = container.mainContext
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        context.insert(english)
        let figure = Self.insert("figure out", into: english, context: context, contexts: 3, images: 3)
        Self.insert("outage", into: english, context: context, contexts: 1, images: 1)
        try context.save()
        let vocabulary = Vocabulary(container: container)
        #expect(vocabulary.isPersistent)
        let all = Self.externalFiles(in: folder)
        #expect(all.count == 4)

        // The edit removes the newest context of "figure out".
        let word = try #require(vocabulary.words(studyLanguageID: english.id).first { $0.id == figure.id })
        var edit = WordEdit(word)
        edit.toggleRemoval(of: word.contexts[0].id)
        try vocabulary.apply(edit)
        #expect(Self.externalFiles(in: folder).count == 3)
        #expect(Set(Self.externalFiles(in: folder)).isSubset(of: Set(all)))

        // Deleting the word removes its two other images; "outage" keeps its own.
        try vocabulary.deleteWord(id: figure.id)
        let left = Self.externalFiles(in: folder)
        #expect(left.count == 1)
        let outage = try #require(vocabulary.words(studyLanguageID: english.id).first)
        #expect(outage.key == "outage")
        let image = try #require(vocabulary.imageData(occurrenceID: outage.contexts[0].id))
        #expect(image.count == 300_000)

        // Reopening the store brings nothing back.
        let reopened = try HistoryStoreLocation.makeContainer(url: url)
        #expect(try ModelContext(reopened).fetchCount(FetchDescriptor<Occurrence>()) == 1)
        #expect(Self.externalFiles(in: folder) == left)
    }
}
