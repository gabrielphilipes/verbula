import Foundation

/// What P1 does with the activation when it closes (criterion 13).
public enum PanelCloseFocus: Sendable, Equatable {
    /// Verbula is not active: nothing to give back.
    case keep
    /// `NSApp.hide(nil)`: macOS reactivates the previous app, with the focus on the same window.
    case hideApp
    /// Phase 1a: activate the app that was in front when P1 opened.
    case activatePrevious

    /// - Parameters:
    ///   - openedByService: P1 was opened (or last filled) by Services, which activates Verbula.
    ///   - appIsActive: `NSApp.isActive` when P1 closes.
    ///   - otherWindowVisible: another Verbula window that can become main is on screen.
    ///   - hasPreviousApp: the app in front when P1 opened is known and still running.
    public static func decide(
        openedByService: Bool,
        appIsActive: Bool,
        otherWindowVisible: Bool,
        hasPreviousApp: Bool
    ) -> PanelCloseFocus {
        guard appIsActive else { return .keep }
        if openedByService, !otherWindowVisible { return .hideApp }
        return hasPreviousApp ? .activatePrevious : .keep
    }
}
