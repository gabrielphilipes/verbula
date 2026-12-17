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
    @ObservationIgnored private static let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "history"
    )

    public init(container: ModelContainer) {
        self.container = container
        self.context = container.mainContext
        reload()
    }

    /// The most recent record, used by the dedupe rule.
    public var last: HistoryEntry? { entries.first }

    /// Inserts and saves at once, so a record survives an app quit right after it.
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
        // TODO: issue #6 — publish the entry only after the save succeeds
        context.insert(record)
        do {
            try context.save()
        } catch {
            Self.logger.error("Saving a history record failed: \(error.localizedDescription, privacy: .public)")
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
