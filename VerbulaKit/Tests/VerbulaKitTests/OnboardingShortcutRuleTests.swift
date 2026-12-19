import Capture
import Testing

/// AD-051, criteria 20-22 and 49: what a shortcut or Services does while the onboarding is open.
@Suite("OnboardingShortcutRule (criteria 20-22, 49)")
struct OnboardingShortcutRuleTests {
    @Test func closedOnboardingLetsEverythingThrough() {
        for action in ShortcutAction.allCases {
            #expect(OnboardingShortcutRule.decide(action, onboarding: .closed) == .passThrough)
        }
        #expect(OnboardingShortcutRule.decide(nil, onboarding: .closed) == .passThrough)
    }

    @Test func onO4OpenPanelOpensAndTheOthersOnlyConfirm() {
        for firstRun in [true, false] {
            let o4 = OnboardingShortcutRule.Onboarding.open(firstRun: firstRun, onShortcuts: true)
            #expect(OnboardingShortcutRule.decide(.openPanel, onboarding: o4) == .openPanelAndConfirm)
            #expect(OnboardingShortcutRule.decide(.translateSelection, onboarding: o4) == .confirm)
            #expect(OnboardingShortcutRule.decide(.captureScreen, onboarding: o4) == .confirm)
        }
    }

    @Test func firstRunOutsideO4OnlyBringsTheWindowForward() {
        let other = OnboardingShortcutRule.Onboarding.open(firstRun: true, onShortcuts: false)
        for action in ShortcutAction.allCases {
            #expect(OnboardingShortcutRule.decide(action, onboarding: other) == .bringForward)
        }
        #expect(OnboardingShortcutRule.decide(nil, onboarding: other) == .bringForward)
        // Services on the first-run O4 too: the pair is not in use yet.
        #expect(OnboardingShortcutRule.decide(nil, onboarding: .open(firstRun: true, onShortcuts: true)) == .bringForward)
    }

    @Test func reviewOutsideO4KeepsTheAppWorking() {
        let other = OnboardingShortcutRule.Onboarding.open(firstRun: false, onShortcuts: false)
        for action in ShortcutAction.allCases {
            #expect(OnboardingShortcutRule.decide(action, onboarding: other) == .passThrough)
        }
        #expect(OnboardingShortcutRule.decide(nil, onboarding: other) == .passThrough)
        #expect(OnboardingShortcutRule.decide(nil, onboarding: .open(firstRun: false, onShortcuts: true)) == .passThrough)
    }
}

/// Review F1 of phase 1c: the onboarding counts as open for the whole life of its window, so a
/// minimized first-run onboarding still only comes forward (criterion 22).
@Suite("OnboardingWindowPresence (review F1)")
struct OnboardingWindowPresenceTests {
    final class Window {}

    /// The reviewer's probe: open, then minimized. Nothing about the window's visibility reaches the
    /// state, so minimizing it changes nothing.
    @Test func aMinimizedFirstRunStillOnlyComesForward() {
        var presence = OnboardingWindowPresence<Window>()
        #expect(presence.state(onShortcuts: false) == .closed)
        let window = Window()
        presence.opened(window, firstRun: true)
        #expect(presence.isFirstRunOpen)
        #expect(!presence.canOpen)
        let state = presence.state(onShortcuts: false)
        #expect(OnboardingShortcutRule.decide(.translateSelection, onboarding: state) == .bringForward)
        #expect(OnboardingShortcutRule.decide(.captureScreen, onboarding: state) == .bringForward)
        #expect(OnboardingShortcutRule.decide(.openPanel, onboarding: state) == .bringForward)
        #expect(OnboardingShortcutRule.decide(nil, onboarding: state) == .bringForward)
        let closed = presence.closed(window)
        #expect(closed)
        #expect(presence.state(onShortcuts: false) == .closed)
        #expect(presence.canOpen)
    }

    /// Review note: closing an older window never clears the open one.
    @Test func closingAnotherWindowChangesNothing() {
        var presence = OnboardingWindowPresence<Window>()
        let open = Window()
        presence.opened(open, firstRun: false)
        let closedOther = presence.closed(Window())
        let closedNil = presence.closed(nil)
        #expect(!closedOther && !closedNil)
        #expect(presence.window === open)
        #expect(presence.state(onShortcuts: true) == .open(firstRun: false, onShortcuts: true))
    }
}
