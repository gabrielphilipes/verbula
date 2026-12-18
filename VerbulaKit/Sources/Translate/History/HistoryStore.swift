import Foundation
import Observation
import SwiftData
import os

/// The translation history (Shape 6 and 7): writes `TranslationRecord`s and publishes them, newest
/// first, to J4. It is the only writer of the store, so the published list stays in sync.
@MainActor @Observable
public final class HistoryStore {
    /// Every record, newest first.
    public private(set) var entries: [HistoryEntry] = []

    @ObservationIgnored public let container: ModelContainer
    @ObservationIgnored private let context: ModelContext
    /// Writes the context to disk; tests swap it to make the save fail.
    @ObservationIgnored private let save: (ModelContext) throws -> Void
    @ObservationIgnored private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "history"
    )

    public convenience init(container: ModelContainer) {
        self.init(container: container, save: { try $0.save() })
    }

    init(container: ModelContainer, save: @escaping (ModelContext) throws -> Void) {
        self.container = container
        self.context = container.mainContext
        self.save = save
        reload()
    }

    /// False when the container keeps the history only in memory (the store on disk could not be
    /// opened), so J4 can warn that nothing survives a quit without inspecting the container.
    public var isPersistent: Bool {
        container.configurations.contains { !$0.isStoredInMemoryOnly }
    }

    /// The most recent record, used by the dedupe rule.
    public var last: HistoryEntry? { entries.first }

    /// Inserts and saves at once, so a record survives an app quit right after it. The entry is
    /// published only after the save succeeds; a failed save is rolled back, so `entries` (and the
    /// dedupe rule's `last`) never list a record that is not on disk.
    public func add(_ entry: HistoryEntry) {
        let record = TranslationRecord(
            id: entry.id,
            sourceText: entry.sourceText,
            translatedText: entry.translatedText,
            sourceLanguage: entry.sourceLanguage,
            targetLanguage: entry.targetLanguage,
            origin: entry.originRawValue,
            sourceAppName: entry.sourceAppName,
            createdAt: entry.createdAt
        )
        context.insert(record)
        do {
            try save(context)
        } catch {
            Self.logger.error("Saving a history record failed: \(error.localizedDescription, privacy: .public)")
            context.rollback()
            return
        }
        let index = entries.firstIndex { $0.createdAt <= entry.createdAt } ?? entries.endIndex
        entries.insert(entry, at: index)
    }

    /// Reads every record from the store.
    public func reload() {
        let descriptor = FetchDescriptor<TranslationRecord>(
            sortBy: [SortDescriptor(\.createdAt, order: .reverse)]
        )
        do {
            entries = try context.fetch(descriptor).map(HistoryEntry.init)
        } catch {
            Self.logger.error("Reading the history failed: \(error.localizedDescription, privacy: .public)")
            entries = []
        }
    }
}
