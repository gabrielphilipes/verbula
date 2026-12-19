import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Study
@testable import Translate

/// A2's "Apagar de vez" (2b S5, criteria 36, 39-44; AD-068).
@MainActor
@Suite("Deleting a study language for good (2b criteria 36, 39-44)")
struct DeleteStudyLanguageTests {
    struct Failure: Error {}

    let store = TestDefaults()
    let ticks = StudyLanguagesTests.Ticks()

    func languages(_ container: ModelContainer) -> StudyLanguages {
        let ticks = ticks
        return StudyLanguages(container: container, defaults: store.defaults) {
            ticks.seconds += 1
            return Date(timeIntervalSince1970: 1_800_000_000 + ticks.seconds)
        }
    }

    func vocabulary(
        _ container: ModelContainer,
        save: @escaping (ModelContext) throws -> Void = { try $0.save() }
    ) -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, save: save)
    }

    /// Saves `words` words in `language`, each with `contexts` contexts, every context with an image
    /// big enough to go to `_EXTERNAL_DATA`. Returns the contexts' ids.
    @discardableResult
    func addWords(_ words: Int, contexts: Int = 2, to language: StudyLanguageEntry, in container: ModelContainer) throws -> [UUID] {
        let context = container.mainContext
        let row = try #require(try context.fetch(FetchDescriptor<StudyLanguage>()).first { $0.id == language.id })
        var ids: [UUID] = []
        for index in 0..<words {
            let entry = WordEntry(
                studyLanguageID: language.id, key: "word\(index)", lemma: "word\(index)", partOfSpeech: "noun",
                translation: "palavra", definition: nil, explanation: nil, createdAt: .now
            )
            context.insert(entry)
            entry.studyLanguage = row
            for _ in 0..<contexts {
                let occurrence = Occurrence(
                    sentence: "A word\(index).", sentenceTranslation: "Uma palavra.", form: "word\(index)",
                    formRange: [2, 5], origin: "capture", sourceAppName: nil, createdAt: .now,
                    imageData: Data(repeating: 7, count: 200_000) + Data(UUID().uuidString.utf8)
                )
                context.insert(occurrence)
                occurrence.word = entry
                ids.append(occurrence.id)
            }
        }
        try context.save()
        return ids
    }

    func addRecords(_ count: Int, in container: ModelContainer) throws {
        for index in 0..<count {
            container.mainContext.insert(TranslationRecord(
                sourceText: "text \(index)", translatedText: "texto \(index)", sourceLanguage: "en",
                targetLanguage: "pt-BR", origin: "typed", sourceAppName: nil, createdAt: .now
            ))
        }
        try container.mainContext.save()
    }

    func count<T: PersistentModel>(_ type: T.Type, in container: ModelContainer) throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<T>())
    }

    // Criterion 36 (AD-068)
    @Test func theOnlyLanguageOfTheListCannotBeDeleted() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        let english = languages.choose(native: "pt-BR", study: "en")
        // A language of another native and an archived one do not count.
        languages.add(native: "es", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        #expect(languages.archive(spanish.id))
        #expect(!languages.canDelete(english.id))
        #expect(!languages.canDelete(spanish.id))
        #expect(throws: StudyLanguageDeletionError.notDeletable) {
            try vocabulary(container).deleteStudyLanguage(id: english.id, languages: languages)
        }
        #expect(try count(StudyLanguage.self, in: container) == 3)

        let french = languages.add(native: "pt-BR", study: "fr")
        #expect(languages.canDelete(english.id))
        #expect(languages.canDelete(french.id))
    }

    // Criteria 39, 43
    @Test func deletesOnlyThatPairWithItsWordsAndContexts() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        // The same study language with another native.
        let englishFromSpanish = languages.add(native: "es", study: "en")
        try addWords(3, to: english, in: container)
        try addWords(2, contexts: 1, to: spanish, in: container)
        try addWords(4, contexts: 3, to: englishFromSpanish, in: container)
        try addRecords(5, in: container)
        let vocabulary = vocabulary(container)
        #expect(vocabulary.wordCount(studyLanguageID: spanish.id) == 2)
        #expect(try count(WordEntry.self, in: container) == 9)
        #expect(try count(Occurrence.self, in: container) == 6 + 2 + 12)
        let revision = vocabulary.revision

        try vocabulary.deleteStudyLanguage(id: spanish.id, languages: languages)

        #expect(vocabulary.revision > revision)
        #expect(vocabulary.wordCount(studyLanguageID: spanish.id) == 0)
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 3)
        #expect(vocabulary.wordCount(studyLanguageID: englishFromSpanish.id) == 4)
        #expect(try count(WordEntry.self, in: container) == 7)
        #expect(try count(Occurrence.self, in: container) == 6 + 12)
        #expect(try count(TranslationRecord.self, in: container) == 5)
        #expect(try count(StudyLanguage.self, in: container) == 2)
        // It leaves A2, P0 and the sidebar (all read `languages(native:)`); the active one stays.
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id])
        #expect(languages.languages(native: "es").map(\.id) == [englishFromSpanish.id])
        #expect(languages.active?.id == english.id)
        #expect(store.defaults.string(forKey: StudyLanguages.activeIDKey) == english.id.uuidString)
        // The main context no longer finds it.
        #expect(try container.mainContext.fetchCount(FetchDescriptor<StudyLanguage>()) == 2)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WordEntry>()) == 7)
        #expect(vocabulary.words(studyLanguageID: spanish.id).isEmpty)
        #expect(vocabulary.savedKeys(studyLanguageID: spanish.id).isEmpty)
    }

    // Criterion 39 (AD-053, AD-073)
    @Test func deletingTheActiveLanguageActivatesTheFirstOfTheList() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        let french = languages.add(native: "pt-BR", study: "fr")
        languages.activate(french.id)
        var pairs: [LanguagePair?] = []
        languages.onActivePairChange = { pairs.append($0) }
        try addWords(2, to: english, in: container)
        let vocabulary = vocabulary(container)
        // The sidebar reads the count of the active language before the delete.
        _ = vocabulary.wordCount(studyLanguageID: french.id)

        try vocabulary.deleteStudyLanguage(id: french.id, languages: languages)

        #expect(languages.active?.id == english.id)
        #expect(store.defaults.string(forKey: StudyLanguages.activeIDKey) == english.id.uuidString)
        #expect(pairs.count == 1)
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        // J2 shows the words of the new active language.
        #expect(vocabulary.words(studyLanguageID: english.id).count == 2)
    }

    // Criterion 40
    @Test func addingItAgainCreatesANewPairWithNoWords() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        try addWords(2, to: spanish, in: container)
        let vocabulary = vocabulary(container)
        try vocabulary.deleteStudyLanguage(id: spanish.id, languages: languages)

        let again = languages.add(native: "pt-BR", study: "es")

        #expect(again.id != spanish.id)
        #expect(vocabulary.wordCount(studyLanguageID: again.id) == 0)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["en", "es"])
        #expect(try count(StudyLanguage.self, in: container) == 2)
    }

    // Criterion 41 (AD-053): "−" and "Arquivar" still only archive.
    @Test func archivingStillKeepsTheRowAndItsWords() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        try addWords(2, to: spanish, in: container)
        #expect(languages.archive(spanish.id))
        #expect(try count(StudyLanguage.self, in: container) == 2)
        #expect(vocabulary(container).wordCount(studyLanguageID: spanish.id) == 2)
    }

    // Criterion 42: a failed save keeps the language and leaves the main context alone.
    @Test func aFailedDeleteKeepsTheLanguageAndOtherPendingChanges() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let languages = languages(container)
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        languages.activate(spanish.id)
        try addWords(2, to: spanish, in: container)
        let vocabulary = vocabulary(container) { _ in throw Failure() }
        let revision = vocabulary.revision
        // A change of another part of the app, not yet saved in the shared main context.
        let pending = TranslationRecord(
            sourceText: "pending", translatedText: "pendente", sourceLanguage: "en",
            targetLanguage: "pt-BR", origin: "typed", sourceAppName: nil, createdAt: .now
        )
        container.mainContext.insert(pending)

        #expect(throws: Failure.self) {
            try vocabulary.deleteStudyLanguage(id: spanish.id, languages: languages)
        }

        #expect(container.mainContext.hasChanges)
        #expect(container.mainContext.insertedModelsArray.contains { ($0 as? TranslationRecord)?.id == pending.id })
        #expect(vocabulary.revision == revision)
        #expect(languages.active?.id == spanish.id)
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        #expect(try count(StudyLanguage.self, in: container) == 2)
        #expect(try count(WordEntry.self, in: container) == 2)
        #expect(try count(Occurrence.self, in: container) == 4)
        // The pending change still saves.
        try container.mainContext.save()
        #expect(try count(TranslationRecord.self, in: container) == 1)
    }

    // Criterion 44: the images of every context of the language leave the disk.
    @Test func deletingRemovesTheImagesFromTheStoreOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "verbula-delete-language-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "History.store")
        let external = folder.appending(path: ".History_SUPPORT/_EXTERNAL_DATA", directoryHint: .isDirectory)
        func externalFiles() -> Int {
            (try? FileManager.default.contentsOfDirectory(atPath: external.path()).count) ?? 0
        }
        do {
            let container = try HistoryStoreLocation.makeContainer(url: url)
            let languages = languages(container)
            let english = languages.choose(native: "pt-BR", study: "en")
            let spanish = languages.add(native: "pt-BR", study: "es")
            try addWords(1, contexts: 2, to: english, in: container)
            try addWords(3, contexts: 2, to: spanish, in: container)
            #expect(externalFiles() == 8)

            try vocabulary(container).deleteStudyLanguage(id: spanish.id, languages: languages)

            #expect(externalFiles() == 2)
        }
        // Opening the store again brings nothing back.
        let reopened = ModelContext(try HistoryStoreLocation.makeContainer(url: url))
        #expect(try reopened.fetchCount(FetchDescriptor<StudyLanguage>()) == 1)
        #expect(try reopened.fetchCount(FetchDescriptor<Occurrence>()) == 2)
        #expect(externalFiles() == 2)
    }
}
