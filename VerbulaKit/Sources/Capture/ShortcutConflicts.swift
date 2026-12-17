import Foundation

/// The three global shortcuts of Verbula, the rows of A3 (AD-014). The raw values are the
/// `KeyboardShortcuts.Name` of each one (door 1 of the plan: the `UserDefaults` keys).
public enum ShortcutAction: String, CaseIterable, Sendable {
    /// ⌃⌥T, "Abrir o painel de tradução".
    case openPanel
    /// ⌃⌥S, "Traduzir a seleção".
    case translateSelection
    /// ⌃⌥C, "Capturar da tela".
    case captureScreen
}

/// A key combination as the shortcut package stores it: Carbon key code and Carbon modifiers.
public struct ShortcutKeys: Hashable, Sendable {
    public let carbonKeyCode: Int
    public let carbonModifiers: Int

    public init(carbonKeyCode: Int, carbonModifiers: Int) {
        self.carbonKeyCode = carbonKeyCode
        self.carbonModifiers = carbonModifiers
    }
}

/// Criterion 31 and Q22: a combination already used by another Verbula action is refused.
/// Combinations taken by the system (Spotlight's ⌘Space…) are not decided here: the
/// `KeyboardShortcuts.Recorder` warns about them with its own alert (AD-017).
public enum ShortcutConflicts {
    /// The other action that already uses `candidate`, or `nil` when the recording can be saved.
    /// Recording the action's own current combination again is not a conflict.
    /// - Parameter current: the combination each action has now (`nil` when the author cleared it).
    public static func otherAction(
        using candidate: ShortcutKeys,
        recordingFor action: ShortcutAction,
        current: (ShortcutAction) -> ShortcutKeys?
    ) -> ShortcutAction? {
        ShortcutAction.allCases.first { other in
            other != action && current(other) == candidate
        }
    }
}
