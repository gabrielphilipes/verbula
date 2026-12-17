import AppKit
import Translate

/// The general `NSPasteboard` (criterion 12). It only writes: nothing is ever pasted into another app.
@MainActor
struct GeneralPasteboard: PasteboardWriting {
    func write(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }
}
