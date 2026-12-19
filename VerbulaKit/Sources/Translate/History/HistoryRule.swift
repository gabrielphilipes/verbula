import Capabilities
import Foundation

/// Criterion 21: when a P1 translation becomes a history record.
///
/// Triggers (each one calls `HistoryRecorder.recordCurrent()`, or the paste hook for the third):
/// - P1 closes (Esc, ⌘↩, click outside);
/// - the translation is copied;
/// - a completed translation is replaced by pasted text (typing over it records nothing, so the
///   intermediate drafts of a typed text never reach the history);
/// - the app quits or the macOS session ends (criterion 39).
public enum HistoryRule {
    /// Record `candidate` unless there is no completed translation, or its source text and direction
    /// are the same as the last record (the same text in the other direction is a new record).
    public static func shouldRecord(_ candidate: CompletedTranslation?, last: HistoryEntry?) -> Bool {
        guard let candidate, !normalized(candidate.sourceText).isEmpty else { return false }
        guard let last else { return true }
        let sameText = normalized(last.sourceText) == normalized(candidate.sourceText)
        let sameDirection = LanguageTag.canonical(last.sourceLanguage) == LanguageTag.canonical(candidate.direction.source)
            && LanguageTag.canonical(last.targetLanguage) == LanguageTag.canonical(candidate.direction.target)
        return !(sameText && sameDirection)
    }

    /// Leading and trailing whitespace does not make a text different.
    static func normalized(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
