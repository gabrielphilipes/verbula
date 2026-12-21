import Foundation
import SQLite3
import SwiftData
import Testing
@testable import Study
@testable import Translate

/// A6 "Apagar todos os dados" (phase 3b S4, criteria 18-23, 20b, 25; AD-129, AD-135).
@MainActor
@Suite("Erase all data: StoreEraser, StoreCompactor and the confirmation (3b criteria 18-23)")
struct EraseAllDataTests {
    struct Failure: Error {}

    /// Text that only the erased rows hold, looked for in the bytes of the store files.
    static let secretSentence = "ZQXSECRETSENTENCE-erased-context"
    static let secretHistory = "ZQXSECRETHISTORY-erased-translation"

    /// A temporary folder with the store and a sibling folder holding an "exported" file.
    final class Disk {
        let root = FileManager.default.temporaryDirectory.appending(path: "verbula-3b-erase-\(UUID().uuidString)")
        var storeFolder: URL { root.appending(path: "Store") }
        var storeURL: URL { storeFolder.appending(path: HistoryStoreLocation.fileName) }
        var exported: URL { root.appending(path: "Exports/Verbula – Inglês.csv") }

        deinit { try? FileManager.default.removeItem(at: root) }

        /// The bytes of the `.store`, `-wal` and `-shm` files.
        func storeBytes() throws -> Data {
            var all = Data()
            for suffix in ["", "-wal", "-shm"] {
                let url = URL(filePath: storeURL.path + suffix)
                if FileManager.default.fileExists(atPath: url.path) { all += try Data(contentsOf: url) }
            }
            return all
        }

        func externalFiles() -> [URL] {
            let all = FileManager.default.enumerator(at: storeFolder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
            return all.filter { $0.path.contains("_EXTERNAL_DATA") && !$0.hasDirectoryPath }
        }
    }

    /// Two languages (one archived), words with contexts (some with an image), a review state, an
    /// answer each, and history records.
    @discardableResult
    static func fill(_ container: ModelContainer) throws -> (english: StudyLanguage, spanish: StudyLanguage) {
        let context = container.mainContext
        let english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        let spanish = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: .now)
        spanish.archivedAt = Date(timeIntervalSince1970: 1_800_000_000)
        [english, spanish].forEach(context.insert)
        for (index, (key, language)) in [("backlog", english), ("deploy", english), ("hola", spanish)].enumerated() {
            let entry = WordEntry(
                studyLanguageID: language.id, key: key, lemma: key, partOfSpeech: "noun", translation: "t",
                definition: nil, explanation: nil, createdAt: .now
            )
            context.insert(entry)
            entry.studyLanguage = language
            for contextIndex in 0..<2 {
                let image = contextIndex == 0
                    ? Data(repeating: UInt8(index), count: 200_000) + Data(UUID().uuidString.utf8)
                    : nil
                let occurrence = Occurrence(
                    sentence: "\(secretSentence) \(key) \(contextIndex).", sentenceTranslation: "x", form: key,
                    formRange: [0, 1], origin: "capture", sourceAppName: nil, createdAt: .now, imageData: image
                )
                context.insert(occurrence)
                occurrence.word = entry
            }
            let state = ReviewState(
                wordID: entry.id, state: 2, step: nil, stability: 3, difficulty: 5, due: .now, lastReview: .now
            )
            context.insert(state)
            state.word = entry
            let log = ReviewLog(
                studyLanguageID: language.id, rating: 3, stateBefore: 0, reviewedAt: .now, countsForDay: .now,
                clearedQueue: false, durationSeconds: 4
            )
            context.insert(log)
            log.word = entry
        }
        for index in 0..<3 {
            context.insert(TranslationRecord(
                sourceText: "\(secretHistory) \(index)", translatedText: "texto \(index)", sourceLanguage: "en",
                targetLanguage: "pt-BR", origin: "typed", sourceAppName: nil, createdAt: .now
            ))
        }
        try context.save()
        return (english, spanish)
    }

    /// Words, contexts, review states, answers, history records, study languages.
    static func counts(_ container: ModelContainer) throws -> [Int] {
        let fresh = ModelContext(container)
        return [
            try fresh.fetchCount(FetchDescriptor<WordEntry>()),
            try fresh.fetchCount(FetchDescriptor<Occurrence>()),
            try fresh.fetchCount(FetchDescriptor<ReviewState>()),
            try fresh.fetchCount(FetchDescriptor<ReviewLog>()),
            try fresh.fetchCount(FetchDescriptor<TranslationRecord>()),
            try fresh.fetchCount(FetchDescriptor<StudyLanguage>()),
        ]
    }

    // MARK: StoreEraser

    // Criteria 19, 20, 21 (AD-129) with a store on disk: everything but the study languages goes,
    // no image file is left, UserDefaults and a file outside the store stay.
    @Test func eraseDeletesTheDataAndKeepsLanguagesSettingsAndOtherFiles() throws {
        let disk = Disk()
        let container = try HistoryStoreLocation.makeContainer(url: disk.storeURL)
        let (english, spanish) = try Self.fill(container)
        try FileManager.default.createDirectory(at: disk.exported.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("lemma,translation\n".utf8).write(to: disk.exported)
        let store = TestDefaults()
        store.defaults.set("en", forKey: "studyLanguages.active")
        store.defaults.set(true, forKey: "reminder.enabled")
        let defaultsBefore = store.defaults.persistentDomain(forName: store.name)

        let vocabulary = Vocabulary(container: container)
        let history = HistoryStore(container: container)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == ["backlog", "deploy"])
        #expect(vocabulary.savedKeys(studyLanguageID: spanish.id) == ["hola"])
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 2)
        #expect(history.entries.count == 3)
        #expect(try Self.counts(container) == [3, 6, 3, 3, 3, 2])
        #expect(disk.externalFiles().count == 3)
        let revision = vocabulary.revision

        try StoreEraser.eraseAll(vocabulary: vocabulary, history: history)

        #expect(try Self.counts(container) == [0, 0, 0, 0, 0, 2])
        #expect(disk.externalFiles().isEmpty)
        #expect(FileManager.default.fileExists(atPath: disk.exported.path))
        #expect(store.defaults.persistentDomain(forName: store.name) as NSDictionary? == defaultsBefore as NSDictionary?)
        // The languages stay as they were, the archived one archived.
        let languages = try ModelContext(container).fetch(FetchDescriptor<StudyLanguage>())
        #expect(Set(languages.map(\.id)) == [english.id, spanish.id])
        #expect(languages.first { $0.id == spanish.id }?.archivedAt == Date(timeIntervalSince1970: 1_800_000_000))
        // Criterion 20 (H1): the readers see the empty store at once.
        #expect(vocabulary.revision == revision + 1)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id).isEmpty)
        #expect(vocabulary.savedKeys(studyLanguageID: spanish.id).isEmpty)
        #expect(vocabulary.words(studyLanguageID: english.id).isEmpty)
        #expect(vocabulary.wordCount(studyLanguageID: english.id) == 0)
        #expect(history.entries.isEmpty)

        // Reopening the store brings nothing back; the app keeps saving.
        let reopened = try HistoryStoreLocation.makeContainer(url: disk.storeURL)
        #expect(try Self.counts(reopened) == [0, 0, 0, 0, 0, 2])
        history.add(HistoryEntry(
            sourceText: "after", translatedText: "depois", sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: .typed, sourceAppName: nil, createdAt: .now
        ))
        #expect(history.entries.count == 1)
    }

    // Criterion 23 (AD-103): a failed save changes nothing; the retry erases.
    @Test func failedEraseChangesNothing() throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let (english, _) = try Self.fill(container)
        var fail = true
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { context in
            if fail { throw Failure() }
            try context.save()
        })
        let history = HistoryStore(container: container)
        let keys = vocabulary.savedKeys(studyLanguageID: english.id)
        let revision = vocabulary.revision

        #expect(throws: Failure.self) { try StoreEraser.eraseAll(vocabulary: vocabulary, history: history) }

        #expect(try Self.counts(container) == [3, 6, 3, 3, 3, 2])
        #expect(vocabulary.revision == revision)
        #expect(vocabulary.savedKeys(studyLanguageID: english.id) == keys)
        #expect(history.entries.count == 3)
        #expect(container.mainContext.deletedModelsArray.isEmpty)

        // The dropped context never faults a row the retry deleted (it read every row before
        // deleting: a cascade-loaded `ReviewState` in a dropped context traps once its row is gone).
        RunLoop.main.run(until: .now + 0.1)
        fail = false
        try StoreEraser.eraseAll(vocabulary: vocabulary, history: history)
        RunLoop.main.run(until: .now + 0.1)
        #expect(try Self.counts(container) == [0, 0, 0, 0, 0, 2])
        #expect(history.entries.isEmpty)
    }

    // MARK: StoreCompactor

    // Criterion 20b (H5, AD-135): after erasing and compacting, no deleted text is left in the
    // bytes of the store, its journal or its shared memory; the container keeps working.
    @Test func compactionLeavesNoErasedTextInTheFiles() throws {
        let disk = Disk()
        let container = try HistoryStoreLocation.makeContainer(url: disk.storeURL)
        try Self.fill(container)
        let vocabulary = Vocabulary(container: container)
        let history = HistoryStore(container: container)
        let secrets = [Data(Self.secretSentence.utf8), Data(Self.secretHistory.utf8)]
        #expect(try secrets.allSatisfy { try disk.storeBytes().range(of: $0) != nil })

        try StoreEraser.eraseAll(vocabulary: vocabulary, history: history)
        // The rows are gone, but their text is still in the files (the reason for the compaction).
        #expect(try secrets.allSatisfy { try disk.storeBytes().range(of: $0) != nil })
        let compactor = StoreCompactor(container: container)
        #expect(compactor.storeURL?.standardizedFileURL == disk.storeURL.standardizedFileURL)
        try compactor.compact()

        let bytes = try disk.storeBytes()
        #expect(!bytes.isEmpty)
        for secret in secrets { #expect(bytes.range(of: secret) == nil) }
        // The open container still reads and writes.
        history.add(HistoryEntry(
            sourceText: "after", translatedText: "depois", sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: .typed, sourceAppName: nil, createdAt: .now
        ))
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<TranslationRecord>()) == 1)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<StudyLanguage>()) == 2)
    }

    // Assumptions "Store só na memória": no file, nothing to compact, nothing fails.
    @Test func memoryStoreHasNothingToCompact() async throws {
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let compactor = StoreCompactor(container: container)
        #expect(compactor.storeURL == nil)
        try compactor.compact()
        let store = TestDefaults()
        #expect(await compactor.compactAfterErase(defaults: store.defaults))
        #expect(!store.defaults.bool(forKey: StoreCompactor.pendingKey))
    }

    // Criterion 20b: a failed compaction leaves the flag set; the launch retries until it works
    // and then clears it. A missing file is never created.
    @Test func failedCompactionIsRetriedAtLaunch() async throws {
        let disk = Disk()
        try FileManager.default.createDirectory(at: disk.storeFolder, withIntermediateDirectories: true)
        // Not a database: every step fails.
        try Data(repeating: 0x41, count: 8192).write(to: disk.storeURL)
        let store = TestDefaults()
        let compactor = StoreCompactor(storeURL: disk.storeURL)

        #expect(await !compactor.compactAfterErase(defaults: store.defaults))
        #expect(store.defaults.bool(forKey: StoreCompactor.pendingKey))
        #expect(!compactor.runPending(defaults: store.defaults))
        #expect(store.defaults.bool(forKey: StoreCompactor.pendingKey))

        // The next launch finds a valid store: the compaction runs and the flag goes.
        try FileManager.default.removeItem(at: disk.storeURL)
        let container = try HistoryStoreLocation.makeContainer(url: disk.storeURL)
        try Self.fill(container)
        #expect(compactor.runPending(defaults: store.defaults))
        #expect(!store.defaults.bool(forKey: StoreCompactor.pendingKey))
        // Without the flag, nothing runs.
        #expect(!compactor.runPending(defaults: store.defaults))
        #expect(try Self.counts(container) == [3, 6, 3, 3, 3, 2])

        let missing = StoreCompactor(storeURL: disk.root.appending(path: "None/Verbula.store"))
        try missing.compact()
        #expect(!FileManager.default.fileExists(atPath: disk.root.appending(path: "None").path))
    }

    // Criterion 20b: SQLite busy for longer than the timeout is a failure, not a hang.
    @Test func busyStoreFailsTheCompaction() async throws {
        let disk = Disk()
        let container = try HistoryStoreLocation.makeContainer(url: disk.storeURL)
        try Self.fill(container)
        // Another connection holds a write lock.
        var other: OpaquePointer?
        #expect(sqlite3_open_v2(disk.storeURL.path, &other, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        defer { sqlite3_close_v2(other) }
        #expect(sqlite3_exec(other, "BEGIN EXCLUSIVE;", nil, nil, nil) == SQLITE_OK)
        let store = TestDefaults()
        let compactor = StoreCompactor(container: container)

        #expect(await !compactor.compactAfterErase(defaults: store.defaults))
        #expect(store.defaults.bool(forKey: StoreCompactor.pendingKey))

        #expect(sqlite3_exec(other, "COMMIT;", nil, nil, nil) == SQLITE_OK)
        #expect(await compactor.compactAfterErase(defaults: store.defaults))
        #expect(!store.defaults.bool(forKey: StoreCompactor.pendingKey))
    }

    // MARK: Confirmation

    // Criteria 18, 25 and Must never "Apagar sem confirmar": only "Apagar tudo" while the alert is
    // shown erases; Cancelar, Esc or closing it never do, and a second answer does nothing.
    @Test func onlyTheConfirmedAlertErases() {
        let confirmation = EraseConfirmation()
        #expect(!confirmation.confirm())

        confirmation.ask()
        #expect(confirmation.isConfirming)
        confirmation.cancel()
        #expect(!confirmation.isConfirming)
        #expect(!confirmation.confirm())

        confirmation.ask()
        #expect(confirmation.confirm())
        #expect(!confirmation.isConfirming)
        #expect(!confirmation.confirm())
    }
}
