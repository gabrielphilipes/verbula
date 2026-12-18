import AppKit
import KeyboardShortcuts

extension NSMenuItem {
    /// Criterion 27: the P0 item shows the shortcut the author recorded in A3 for `name`, and nothing
    /// once it is cleared (×). `setShortcut(for:)` follows later changes by itself. The key
    /// equivalent is emptied first: the package restores the item's original key equivalent when
    /// the shortcut is cleared, and a cleared shortcut must show nothing.
    @MainActor
    func showCurrentShortcut(for name: KeyboardShortcuts.Name) {
        keyEquivalent = ""
        keyEquivalentModifierMask = []
        setShortcut(for: name)
    }
}
