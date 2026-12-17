import Foundation
import SwiftData
import Testing
@testable import Translate

@MainActor
@Suite("History store (criterion 31)")
struct HistoryStoreTests {
    /// Writes with SchemaV1, closes, reopens through VerbulaMigrationPlan at the same URL, reads all back.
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
            for: Schema(versionedSchema: SchemaV1.self),
            migrationPlan: VerbulaMigrationPlan.self,
            configurations: ModelConfiguration(url: url)
        )
        let records = try ModelContext(container).fetch(
            FetchDescriptor<TranslationRecord>(sortBy: [SortDescriptor(\.createdAt)])
        )
        #expect(records.map(HistoryEntry.init) == written)
        #expect(HistoryStore(container: container).entries.map(\.id) == written.reversed().map(\.id))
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
        #expect(VerbulaMigrationPlan.schemas.count == 1)
    }
}
