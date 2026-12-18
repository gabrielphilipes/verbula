import SwiftUI

/// O4 · Atalhos (frame `o4-a`). Placeholder until S2 of phase 1c: the title; S2 adds the three
/// `KeyboardShortcuts.Recorder` rows and "Experimente agora" (criteria 19-21), with
/// `OnboardingShortcutRule` plugged into `Triggers.intercept`.
struct OnboardingShortcutsView: View {
    let model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "Atalhos"))
                .padding(.top, 14)
            Spacer(minLength: 0)
        }
    }
}
