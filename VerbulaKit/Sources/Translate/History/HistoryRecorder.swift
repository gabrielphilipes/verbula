import Capabilities
import Foundation

/// Where the text in P1 came from, kept with each record (criteria 11, 25).
public struct RecordSource: Sendable, Hashable {
    public let origin: RecordOrigin
    /// Localized name of the app the text came from; `nil` when unknown.
    public let appName: String?

    public init(origin: RecordOrigin, appName: String? = nil) {
        self.origin = origin
        let trimmed = appName?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appName = trimmed?.isEmpty == false ? trimmed : nil
    }

    /// Typed or pasted in P1 (phase 1a).
    public static let typed = RecordSource(origin: .typed)
}

/// Turns P1 translations into history records (criteria 21 and 39), applying `HistoryRule`.
///
/// Entry point for every trigger: `recordCurrent()`. The app calls it when P1 closes, when the
/// translation is copied (the copy action must call it too) and when the app quits or the session
/// ends. The paste trigger and the pair change (1c criterion 33) are wired here, through
/// `TranslationController.onCompletedTranslationReplacedByPaste` and `onWillChangePair`.
@MainActor
public final class HistoryRecorder {
    private let controller: TranslationController
    private let store: HistoryStore
    private let now: () -> Date
    /// Origin and app of the text P1 shows now. P1 sets it when it opens or its text is replaced;
    /// every record (close, copy, quit, paste over a translation) uses the value it has at that moment.
    public var source: RecordSource = .typed

    public init(controller: TranslationController, store: HistoryStore, now: @escaping () -> Date = Date.init) {
        self.controller = controller
        self.store = store
        self.now = now
        controller.onCompletedTranslationReplacedByPaste = { [weak self] completed in
            guard let self else { return }
            self.record(completed, source: self.source)
        }
        controller.onWillChangePair = { [weak self] in
            self?.recordCurrent()
        }
    }

    /// Records the translation P1 shows now, if it is complete and not the same as the last record.
    /// Returns whether a record was written.
    @discardableResult
    public func recordCurrent() -> Bool {
        record(controller.completedTranslation, source: source)
    }

    @discardableResult
    func record(_ completed: CompletedTranslation?, source: RecordSource) -> Bool {
        guard HistoryRule.shouldRecord(completed, last: store.last), let completed else { return false }
        store.add(HistoryEntry(
            sourceText: HistoryRule.normalized(completed.sourceText),
            translatedText: completed.translatedText,
            // Criterion 59 (door 2): the canonical tag, whatever variant the system list gave.
            sourceLanguage: LanguageTag.canonical(completed.direction.source),
            targetLanguage: LanguageTag.canonical(completed.direction.target),
            origin: source.origin,
            sourceAppName: source.appName,
            createdAt: now()
        ))
        return true
    }
}
