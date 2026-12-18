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
