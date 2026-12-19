import Foundation
import SwiftData
import Testing
@testable import Translate

/// The plan the 1a/1b builds opened the store with: only `SchemaV1`.
private enum PhaseOneBPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

@MainActor
@Suite("Schema V1 → V2 (criterion 3, door 1)")
struct SchemaMigrationTests {
    let folder = FileManager.default.temporaryDirectory
        .appending(path: "VerbulaKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)

    /// Writes a store as the 1b app did, then closes it.
    private func writeV1Store(at url: URL, records: [HistoryEntry]) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            migrationPlan: PhaseOneBPlan.self,
            configurations: ModelConfiguration(url: url)
        )
        let context = ModelContext(container)
        for entry in records {
            context.insert(SchemaV1.TranslationRecord(
                id: entry.id, sourceText: entry.sourceText, translatedText: entry.translatedText,
                sourceLanguage: entry.sourceLanguage, targetLanguage: entry.targetLanguage,
                origin: entry.originRawValue, sourceAppName: entry.sourceAppName, createdAt: entry.createdAt
            ))
        }
        try context.save()
    }

    @Test func threeV1RecordsMigrateIdentical() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        let written = [
            HistoryEntry(sourceText: "The rollout was delayed.", translatedText: "O lançamento atrasou.",
                         sourceLanguage: "en", targetLanguage: "pt-BR", origin: .typed,
                         createdAt: Date(timeIntervalSince1970: 1_800_000_001)),
            HistoryEntry(sourceText: "Reunião às 10h", translatedText: "Meeting at 10", sourceLanguage: "pt-BR",
                         targetLanguage: "en", origin: .selection, sourceAppName: "Safari",
                         createdAt: Date(timeIntervalSince1970: 1_800_000_002)),
            HistoryEntry(sourceText: "Ship it", translatedText: "Pode lançar", sourceLanguage: "en",
                         targetLanguage: "pt-BR", origin: .capture, sourceAppName: "Preview",
                         createdAt: Date(timeIntervalSince1970: 1_800_000_003)),
        ]
        try writeV1Store(at: url, records: written)

        let container = try HistoryStoreLocation.makeContainer(url: url)
        let context = ModelContext(container)
        let records = try context.fetch(FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)]))
        #expect(records.map(HistoryEntry.init) == written)
        #expect(try context.fetchCount(FetchDescriptor<StudyLanguage>()) == 0)

        // The migrated store takes study languages.
        context.insert(StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now))
        try context.save()
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<StudyLanguage>()) == 1)
    }

    @Test func emptyV1StoreOpensWithoutLanguages() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        try writeV1Store(at: url, records: [])
        let container = try HistoryStoreLocation.makeContainer(url: url)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<TranslationRecord>()) == 0)
        #expect(try context.fetchCount(FetchDescriptor<StudyLanguage>()) == 0)
    }
}
