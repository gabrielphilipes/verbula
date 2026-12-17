import Foundation

/// Turns P1 translations into history records (criteria 21 and 39), applying `HistoryRule`.
///
/// Entry point for every trigger: `recordCurrent()`. The app calls it when P1 closes, when the
/// translation is copied (the copy action must call it too) and when the app quits or the session
/// ends. The paste trigger is wired here, through `TranslationController.onCompletedTranslationReplacedByPaste`.
@MainActor
public final class HistoryRecorder {
    private let controller: TranslationController
    private let store: HistoryStore
    private let now: () -> Date

    public init(controller: TranslationController, store: HistoryStore, now: @escaping () -> Date = Date.init) {
        self.controller = controller
        self.store = store
        self.now = now
        controller.onCompletedTranslationReplacedByPaste = { [weak self] completed in
            self?.record(completed)
        }
    }

    /// Records the translation P1 shows now, if it is complete and not the same as the last record.
    /// Returns whether a record was written.
    @discardableResult
    public func recordCurrent() -> Bool {
        record(controller.completedTranslation)
    }

    @discardableResult
    func record(_ completed: CompletedTranslation?) -> Bool {
        guard HistoryRule.shouldRecord(completed, last: store.last), let completed else { return false }
        store.add(HistoryEntry(
            sourceText: HistoryRule.normalized(completed.sourceText),
            translatedText: completed.translatedText,
            sourceLanguage: completed.direction.source.bcp47Tag,
            targetLanguage: completed.direction.target.bcp47Tag,
            origin: .typed, // phase 1a: P1 only has typed/pasted text
            sourceAppName: nil,
            createdAt: now()
        ))
        return true
    }
}
