import Foundation
import SwiftData
import Testing
@testable import Translate

@MainActor
@Suite("History store (criterion 31)")
struct HistoryStoreTests {
    /// Writes with the current schema, closes, reopens through VerbulaMigrationPlan at the same URL, reads all back.
    @Test func recordsSurviveReopeningThroughTheMigrationPlan() throws {
        let folder = FileManager.default.temporaryDirectory
            .appending(path: "VerbulaKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Nested/Verbula.store")

        let written = (0..<3).map { index in
            HistoryEntry(
                sourceText: "Text \(index)", translatedText: "Texto \(index)",
                sourceLanguage: "en", targetLanguage: "pt-BR", origin: .typed,
                createdAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(index))
            )
        }

        do {
            let store = HistoryStore(container: try HistoryStoreLocation.makeContainer(url: url))
            for entry in written { store.add(entry) }
        } // container released: the store is closed

        #expect(FileManager.default.fileExists(atPath: url.path(percentEncoded: false)))

        let container = try ModelContainer(
            for: Schema(versionedSchema: CurrentSchema.self),
            migrationPlan: VerbulaMigrationPlan.self,
            configurations: ModelConfiguration(url: url)
        )
        let records = try ModelContext(container).fetch(
            FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)])
        )
        #expect(records.map(HistoryEntry.init) == written)
        #expect(HistoryStore(container: container).entries.map(\.id) == written.reversed().map(\.id))
    }

    /// Issue #6: a failed save publishes nothing and leaves no pending insert behind, so a later
    /// save cannot write it and the dedupe rule keeps comparing against the last saved record.
    @Test func failedSaveIsRolledBackAndNotPublished() throws {
        struct SaveFailed: Error {}
        var failNextSave = false
        let container = try HistoryStoreLocation.makeInMemoryContainer()
        let store = HistoryStore(container: container) { context in
            if failNextSave { throw SaveFailed() }
            try context.save()
        }
        func entry(_ index: Int) -> HistoryEntry {
            HistoryEntry(
                sourceText: "Text \(index)", translatedText: "Texto \(index)",
                sourceLanguage: "en", targetLanguage: "pt-BR", origin: .typed,
                createdAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(index))
            )
        }
        let saved = entry(0)
        store.add(saved)

        failNextSave = true
        store.add(entry(1))
        #expect(store.entries.map(\.id) == [saved.id])
        #expect(store.last?.id == saved.id)
        #expect(!container.mainContext.hasChanges)
        #expect(try container.mainContext.fetch(FetchDescriptor<TranslationRecord>()).map(\.id) == [saved.id])

        failNextSave = false
        let next = entry(2)
        store.add(next)
        let stored = try ModelContext(container).fetch(
            FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)])
        )
        #expect(stored.map(\.id) == [saved.id, next.id])
        #expect(store.entries.map(\.id) == [next.id, saved.id])
    }

    /// Issue #5: the fallback container reports that the history is not being saved.
    @Test func persistenceFlagFollowsTheContainer() throws {
        #expect(!HistoryStore(container: try HistoryStoreLocation.makeInMemoryContainer()).isPersistent)

        let folder = FileManager.default.temporaryDirectory
            .appending(path: "VerbulaKitTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appending(path: "Verbula.store")
        #expect(HistoryStore(container: try HistoryStoreLocation.makeContainer(url: url)).isPersistent)
    }

    @Test func storeURLsForReleaseAndDebug() {
        let home = URL(filePath: "/Users/someone", directoryHint: .isDirectory)
        let release = HistoryStoreLocation.storeURL(home: home, bundleIdentifier: "io.github.gabrielphilipes.verbula")
        let debug = HistoryStoreLocation.storeURL(home: home, bundleIdentifier: "io.github.gabrielphilipes.verbula.dev")
        #expect(release.path(percentEncoded: false) == "/Users/someone/Library/Application Support/Verbula/Verbula.store")
        #expect(debug.path(percentEncoded: false) == "/Users/someone/Library/Application Support/Verbula Dev/Verbula.store")
    }

    @Test func schemaVersion() {
        #expect(SchemaV1.versionIdentifier == Schema.Version(1, 0, 0))
        #expect(SchemaV2.versionIdentifier == Schema.Version(2, 0, 0))
        #expect(SchemaV3.versionIdentifier == Schema.Version(3, 0, 0))
        #expect(SchemaV4.versionIdentifier == Schema.Version(4, 0, 0))
        #expect(VerbulaMigrationPlan.schemas.map { $0.versionIdentifier } == [
            Schema.Version(1, 0, 0), Schema.Version(2, 0, 0), Schema.Version(3, 0, 0), Schema.Version(4, 0, 0),
        ])
        #expect(VerbulaMigrationPlan.stages.count == 3)
    }
}
