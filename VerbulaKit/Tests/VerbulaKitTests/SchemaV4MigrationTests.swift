import Foundation
import SwiftData
import Testing
@testable import Translate

/// The plan the 2a/2b builds opened the store with: V1, V2 and V3.
private enum PhaseTwoPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self] }
    static var stages: [MigrationStage] {
        [
            .lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self),
            .lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self),
        ]
    }
}

@MainActor
@Suite("Schema V3 → V4 (phase 3a doors 1, 2, criteria 1, 2)")
struct SchemaV4MigrationTests {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "VerbulaKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    static let base = Date(timeIntervalSince1970: 1_800_000_000)
    static let archived = Date(timeIntervalSince1970: 1_800_000_500)
    /// Big enough to go to `_EXTERNAL_DATA` (door 3 of the 2a).
    static let image = Data(repeating: 9, count: 200_000) + Data("capture".utf8)

    /// Writes a store with the frozen V3 types, as the 2b app did, then closes it: 3 translations,
    /// two languages (one archived), and in "en" two words with three contexts, one with an image.
    private func writeV3Store(at url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV3.self),
            migrationPlan: PhaseTwoPlan.self,
            configurations: ModelConfiguration(url: url)
        )
        let context = ModelContext(container)
        for index in 0..<3 {
            context.insert(SchemaV1.TranslationRecord(
                sourceText: "Text \(index)", translatedText: "Texto \(index)", sourceLanguage: "en",
                targetLanguage: "pt-BR", origin: "selection", sourceAppName: "Safari",
                createdAt: Self.base.addingTimeInterval(Double(index))
            ))
        }
        let english = SchemaV3.StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: Self.base)
        let spanish = SchemaV3.StudyLanguage(
            nativeLanguage: "pt-BR", studyLanguage: "es", createdAt: Self.base, archivedAt: Self.archived
        )
        context.insert(english)
        context.insert(spanish)

        let backlog = SchemaV3.WordEntry(
            studyLanguageID: english.id, key: "backlog", lemma: "backlog", partOfSpeech: "noun",
            translation: "acúmulo", definition: "work still to do", explanation: "**Acúmulo** de tarefas.",
            createdAt: Self.base
        )
        let giveUp = SchemaV3.WordEntry(
            studyLanguageID: english.id, key: "give up", lemma: "give up", partOfSpeech: "verb",
            translation: "desistir", definition: nil, explanation: "", createdAt: Self.base.addingTimeInterval(10)
        )
        for word in [backlog, giveUp] {
            context.insert(word)
            word.studyLanguage = english
        }
        let occurrences: [(SchemaV3.WordEntry, SchemaV3.Occurrence)] = [
            (backlog, SchemaV3.Occurrence(
                sentence: "The backlog grew.", sentenceTranslation: "O acúmulo cresceu.", form: "backlog",
                formRange: [4, 7], origin: "capture", sourceAppName: "Preview",
                createdAt: Self.base.addingTimeInterval(1), imageData: Self.image
            )),
            (backlog, SchemaV3.Occurrence(
                sentence: "Clear the backlog.", sentenceTranslation: "Zere o acúmulo.", form: "backlog",
                formRange: [10, 7], origin: "typed", sourceAppName: nil, createdAt: Self.base.addingTimeInterval(2)
            )),
            (giveUp, SchemaV3.Occurrence(
                sentence: "Don't give it up.", sentenceTranslation: "Não desista.", form: "give … up",
                formRange: [6, 4, 14, 2], origin: "selection", sourceAppName: "Mail",
                createdAt: Self.base.addingTimeInterval(3)
            )),
        ]
        for (word, occurrence) in occurrences {
            context.insert(occurrence)
            occurrence.word = word
        }
        try context.save()
    }

    @Test func v3StoreOpensInV4WithEverythingAndNoReviewState() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        try writeV3Store(at: url)

        let container = try HistoryStoreLocation.makeContainer(url: url)
        let context = ModelContext(container)

        // Translation history.
        let records = try context.fetch(FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)]))
        #expect(records.map(\.sourceText) == ["Text 0", "Text 1", "Text 2"])
        #expect(records.allSatisfy { $0.origin == "selection" && $0.sourceAppName == "Safari" })

        // Languages.
        let languages = try context.fetch(FetchDescriptor<StudyLanguage>(sortBy: [SortDescriptor(\.studyLanguage)]))
        #expect(languages.map(\.studyLanguage) == ["en", "es"])
        #expect(languages.map(\.nativeLanguage) == ["pt-BR", "pt-BR"])
        #expect(languages.map(\.archivedAt) == [nil, Self.archived])
        #expect(languages.map(\.words.count) == [2, 0])

        // Words.
        let words = try context.fetch(FetchDescriptor<WordEntry>(sortBy: [SortDescriptor(\.createdAt)]))
        #expect(words.map(\.key) == ["backlog", "give up"])
        let backlog = try #require(words.first)
        #expect(backlog.lemma == "backlog")
        #expect(backlog.partOfSpeech == "noun")
        #expect(backlog.translation == "acúmulo")
        #expect(backlog.definition == "work still to do")
        #expect(backlog.explanation == "**Acúmulo** de tarefas.")
        #expect(backlog.createdAt == Self.base)
        #expect(backlog.studyLanguage?.studyLanguage == "en")
        #expect(backlog.studyLanguageID == languages[0].id)
        #expect(words[1].explanation == "")
        #expect(words[1].definition == nil)

        // Contexts, with the image.
        #expect(try context.fetchCount(FetchDescriptor<Occurrence>()) == 3)
        let contexts = backlog.occurrences.sorted { $0.createdAt < $1.createdAt }
        #expect(contexts.map(\.sentence) == ["The backlog grew.", "Clear the backlog."])
        #expect(contexts.map(\.formRange) == [[4, 7], [10, 7]])
        #expect(contexts.map(\.origin) == ["capture", "typed"])
        #expect(contexts.map(\.sourceAppName) == ["Preview", nil])
        #expect(contexts[0].imageData == Self.image)
        #expect(contexts[1].imageData == nil)
        let split = try #require(words[1].occurrences.first)
        #expect(split.form == "give … up")
        #expect(split.formRange == [6, 4, 14, 2])
        #expect(split.sentenceTranslation == "Não desista.")

        // Criterion 2: nothing is created by the migration; every word is "Nova".
        #expect(try context.fetchCount(FetchDescriptor<ReviewState>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<ReviewLog>()) == 0)
        #expect(words.allSatisfy { $0.review == nil && $0.reviewLogs.isEmpty })
    }

    @Test func migratedStoreKeepsReviewStateAcrossReopening() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        try writeV3Store(at: url)
        let due = Self.base.addingTimeInterval(86_400)
        do {
            let context = ModelContext(try HistoryStoreLocation.makeContainer(url: url))
            let word = try #require(try context.fetch(FetchDescriptor<WordEntry>(sortBy: [SortDescriptor(\.createdAt)])).first)
            let state = ReviewState(
                wordID: word.id, state: 1, step: 0, stability: 0.212, difficulty: 6.4133, due: due, lastReview: Self.base
            )
            context.insert(state)
            word.review = state
            let log = ReviewLog(
                studyLanguageID: word.studyLanguageID, rating: 1, stateBefore: 0, reviewedAt: Self.base,
                countsForDay: Self.base, clearedQueue: false, durationSeconds: 4.5
            )
            context.insert(log)
            log.word = word
            try context.save()
        }
        let reopened = ModelContext(try HistoryStoreLocation.makeContainer(url: url))
        let word = try #require(try reopened.fetch(FetchDescriptor<WordEntry>(sortBy: [SortDescriptor(\.createdAt)])).first)
        let review = try #require(word.review)
        #expect(review.wordID == word.id)
        #expect(review.state == 1)
        #expect(review.step == 0)
        #expect(review.stability == 0.212)
        #expect(review.difficulty == 6.4133)
        #expect(review.due == due)
        #expect(word.reviewLogs.map(\.rating) == [1])
        #expect(word.reviewLogs.first?.durationSeconds == 4.5)
    }

    /// One class in two versions gives them the same checksum and the store crashes on open (2a C1).
    @Test func v3AndV4HaveDifferentEntities() {
        let v3 = Set(Schema(versionedSchema: SchemaV3.self).entities.map(\.name))
        let v4 = Set(Schema(versionedSchema: SchemaV4.self).entities.map(\.name))
        #expect(v3 == ["TranslationRecord", "StudyLanguage", "WordEntry", "Occurrence"])
        #expect(v4 == ["TranslationRecord", "StudyLanguage", "WordEntry", "Occurrence", "ReviewState", "ReviewLog"])
    }
}
