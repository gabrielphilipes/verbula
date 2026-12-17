import Foundation

/// Writes text to a pasteboard. The app injects the general `NSPasteboard`; tests inject a fake.
/// Copying only writes: it never sends a paste to another app (Must never "Panel stealing focus").
@MainActor
public protocol PasteboardWriting {
    func write(_ text: String)
}

extension TranslationController {
    /// The translation "Copiar tradução" and ⌘↩ copy (criterion 12): only a translation of the text
    /// that is in the field now. `nil` while empty, translating, edited since, failed, or with the
    /// models missing (criteria 5, 17, 18).
    public var copyableTranslation: String? {
        guard let translation, translatedSource == sourceText, !failed, !modelMissing, !pairUnsupported else {
            return nil
        }
        return translation
    }

    /// Enables "Copiar tradução" and the copy icon of the target column.
    public var canCopy: Bool { copyableTranslation != nil }

    /// Copies the current translation; returns false (and writes nothing) when there is none.
    @discardableResult
    public func copyTranslation(to pasteboard: any PasteboardWriting) -> Bool {
        guard let text = copyableTranslation else { return false }
        pasteboard.write(text)
        return true
    }
}
