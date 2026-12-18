import SwiftUI

/// O5 · Barra de menus (frame `o5-a`). Placeholder until S2 of phase 1c: the title; S2 adds the
/// menu bar picture, "Abrir ao iniciar a sessão" (`LoginItemRule`) and the disabled daily reminder
/// (criteria 23-25, 27-29). The container already shows "Pular" and "Concluir".
struct OnboardingMenuBarView: View {
    let model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "O Verbula fica na barra de menus"))
                .padding(.top, 2)
            Spacer(minLength: 0)
        }
    }
}
