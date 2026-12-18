import KeyboardShortcuts

/// Door 1 (plan 1b, Landing; AD-014, AD-015): the names are the `UserDefaults` keys of the shortcuts
/// the author records in A3. Renaming one loses the author's shortcut.
extension KeyboardShortcuts.Name {
    /// ⌃⌥T: open P1.
    static let openPanel = Self("openPanel", initial: .init(.t, modifiers: [.control, .option]))
    /// ⌃⌥S: translate the selection.
    static let translateSelection = Self("translateSelection", initial: .init(.s, modifiers: [.control, .option]))
    /// ⌃⌥C: capture from the screen.
    static let captureScreen = Self("captureScreen", initial: .init(.c, modifiers: [.control, .option]))
}
