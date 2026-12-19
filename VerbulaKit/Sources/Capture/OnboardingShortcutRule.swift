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

/// The onboarding window the app opened, from `show(mode:)` until that window closes (criterion 22,
/// Must never "Permissão no onboarding"). It follows the window's lifetime, not its visibility: a
/// minimized (or hidden) onboarding still counts as open, so shortcuts and Services only bring it
/// forward, and a second "Abrir…" brings the same window forward instead of opening another one.
public struct OnboardingWindowPresence<Window: AnyObject> {
    public private(set) var window: Window?
    public private(set) var firstRun = false

    public init() {}

    /// `show(mode:)` with no onboarding open; `false` means bring `window` forward instead.
    public var canOpen: Bool { window == nil }

    public mutating func opened(_ window: Window, firstRun: Bool) {
        self.window = window
        self.firstRun = firstRun
    }

    /// `window` closed. Returns `false`, changing nothing, when it is not the open onboarding.
    @discardableResult
    public mutating func closed(_ window: Window?) -> Bool {
        guard let window, window === self.window else { return false }
        self.window = nil
        firstRun = false
        return true
    }

    public var isFirstRunOpen: Bool { window != nil && firstRun }

    /// The onboarding as `OnboardingShortcutRule` sees it.
    /// - Parameter onShortcuts: O4 is the open window's step.
    public func state(onShortcuts: Bool) -> OnboardingShortcutRule.Onboarding {
        window == nil ? .closed : .open(firstRun: firstRun, onShortcuts: onShortcuts)
    }
}
