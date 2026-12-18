import SwiftUI

/// O3 · Recursos do par (frame `o3-a`). Placeholder until S2 of phase 1c: the title with the active
/// pair; S2 adds the five rows of `PairFeatures`, "Baixar modelos de tradução" and "Baixar depois"
/// (criteria 13-18).
struct OnboardingFeaturesView: View {
    let model: OnboardingModel

    var body: some View {
        let pair = model.languages.activePair
        let native = pair.map { LanguageNames.capitalized($0.native) } ?? ""
        let study = pair.map { LanguageNames.capitalized($0.study) } ?? ""
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "O que funciona em \(native) → \(study)"))
                .padding(.top, 4)
            Spacer(minLength: 0)
        }
    }
}
