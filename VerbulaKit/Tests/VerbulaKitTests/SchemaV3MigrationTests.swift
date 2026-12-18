import Foundation
import SwiftData
import Testing
@testable import Translate

/// The plan the 1c build opened the store with: V1 and V2.
private enum PhaseOneCPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    static var stages: [MigrationStage] { [.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)] }
}

@MainActor
@Suite("Schema V2 → V3 (phase 2a door 1, criterion 19)")
struct SchemaV3MigrationTests {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "VerbulaKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// Writes a store with the frozen V2 types, as the 1c app did, then closes it.
    private func writeV2Store(at url: URL, records: Int, languages: [(String, Date?)]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self),
            migrationPlan: PhaseOneCPlan.self,
            configurations: ModelConfiguration(url: url)
        )
        let context = ModelContext(container)
        for index in 0..<records {
            context.insert(SchemaV1.TranslationRecord(
                sourceText: "Text \(index)", translatedText: "Texto \(index)", sourceLanguage: "en",
                targetLanguage: "pt-BR", origin: "typed", sourceAppName: nil,
                createdAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(index))
            ))
        }
        for (study, archivedAt) in languages {
            context.insert(SchemaV2.StudyLanguage(
                nativeLanguage: "pt-BR", studyLanguage: study, createdAt: .now, archivedAt: archivedAt
            ))
        }
        try context.save()
    }

    @Test func v2StoreOpensWithEverythingAndAnEmptyVocabulary() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        let archived = Date(timeIntervalSince1970: 1_800_000_500)
        try writeV2Store(at: url, records: 3, languages: [("en", nil), ("es", archived)])

        let container = try HistoryStoreLocation.makeContainer(url: url)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<TranslationRecord>()) == 3)
        let languages = try context.fetch(FetchDescriptor<StudyLanguage>(sortBy: [SortDescriptor(\.studyLanguage)]))
        #expect(languages.map(\.studyLanguage) == ["en", "es"])
        #expect(languages.map(\.archivedAt) == [nil, archived])
        #expect(languages.allSatisfy { $0.words.isEmpty })
        #expect(try context.fetchCount(FetchDescriptor<WordEntry>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<Occurrence>()) == 0)
    }

    /// The break round's C1: one class in both versions gives them the same checksum and the store
    /// crashes on open. V2 and V3 must differ in entities.
    @Test func v2AndV3HaveDifferentEntities() {
        let v2 = Set(Schema(versionedSchema: SchemaV2.self).entities.map(\.name))
        let v3 = Set(Schema(versionedSchema: SchemaV3.self).entities.map(\.name))
        #expect(v2 == ["TranslationRecord", "StudyLanguage"])
        #expect(v3 == ["TranslationRecord", "StudyLanguage", "WordEntry", "Occurrence"])
    }

    @Test func migratedStoreKeepsWordsAcrossReopening() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        try writeV2Store(at: url, records: 0, languages: [("en", nil)])
        do {
            let container = try HistoryStoreLocation.makeContainer(url: url)
            let context = ModelContext(container)
            let language = try #require(try context.fetch(FetchDescriptor<StudyLanguage>()).first)
            let word = WordEntry(
                studyLanguageID: language.id, key: "backlog", lemma: "backlog", partOfSpeech: "noun",
                translation: "acúmulo", definition: nil, explanation: nil, createdAt: .now
            )
            context.insert(word)
            word.studyLanguage = language
            let occurrence = Occurrence(
                sentence: "The backlog grew.", sentenceTranslation: "O acúmulo cresceu.", form: "backlog",
                formRange: [4, 7], origin: "typed", sourceAppName: nil, createdAt: .now
            )
            context.insert(occurrence)
            occurrence.word = word
            try context.save()
        }
        let reopened = ModelContext(try HistoryStoreLocation.makeContainer(url: url))
        let word = try #require(try reopened.fetch(FetchDescriptor<WordEntry>()).first)
        #expect(word.studyLanguage?.studyLanguage == "en")
        #expect(word.occurrences.map(\.formRange) == [[4, 7]])
        #expect(word.occurrences.first?.imageData == nil)
    }
}
