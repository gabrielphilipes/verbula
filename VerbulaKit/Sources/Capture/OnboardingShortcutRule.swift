import Foundation

/// What a global shortcut or Services does while the onboarding is open (AD-051, criteria 20-22, 49).
/// `Triggers.intercept` asks it before anything reads the selection or the screen, so the onboarding
/// never reads the screen nor shows a permission prompt (Must never "Permissão no onboarding").
public enum OnboardingShortcutRule {
    /// The onboarding window as the rule sees it.
    public enum Onboarding: Sendable, Equatable {
        case closed
        /// - Parameters:
        ///   - firstRun: the first-run onboarding (closing quits the app), not the A1 review.
        ///   - onShortcuts: O4 is the step on screen.
        case open(firstRun: Bool, onShortcuts: Bool)
    }

    public enum Outcome: Sendable, Equatable {
        /// The gesture does what it does outside the onboarding.
        case passThrough
        /// Criterion 22: only brings the onboarding window forward.
        case bringForward
        /// Criterion 20: opens P1 and O4 shows "<atalho> funcionou: o painel abriu".
        case openPanelAndConfirm
        /// Criterion 21: O4 shows the confirmation only; nothing reads the selection or the screen.
        case confirm
    }

    /// - Parameter action: the shortcut, `nil` for Services.
    public static func decide(_ action: ShortcutAction?, onboarding: Onboarding) -> Outcome {
        guard case .open(let firstRun, let onShortcuts) = onboarding else { return .passThrough }
        if onShortcuts, let action {
            return action == .openPanel ? .openPanelAndConfirm : .confirm
        }
        // Criterion 49: in the review mode the app keeps working; criterion 22: the first run only
        // brings the window forward (Services on O4 included: the pair is not in use yet).
        return firstRun ? .bringForward : .passThrough
    }
}
