import Observation

/// P1 state that belongs to the window, not to the translation: "Fixar" / "Fixado" (criterion 14).
@MainActor @Observable
final class PanelState {
    var isPinned = false
}
