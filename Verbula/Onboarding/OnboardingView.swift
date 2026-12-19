import SwiftUI
import Translate

/// O1–O5 · Proposta A · Assistente centralizado (canvas frames `o1-a`…`o5-a`,
/// `.doan/canvases/1-installation-onboarding.html`): the step in the middle and the footer with
/// "Voltar", the 5 or 6 step dots (criterion 46) and "Pular"/"Continuar"/"Concluir". Each step is its own view.
struct OnboardingView: View {
    static let size = CGSize(width: 620, height: 460)

    let model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            step
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                // `.ob-a-body`: 34 pt from the top (the title bar floats over it), 56 pt at the sides.
                .padding(EdgeInsets(top: 34, leading: 56, bottom: 8, trailing: 56))
            footer
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .background(Color(nsColor: .textBackgroundColor))
        .ignoresSafeArea()
        .task { await model.load() }
    }

    @ViewBuilder private var step: some View {
        switch model.step {
        case .welcome: OnboardingWelcomeView()
        case .languages: OnboardingLanguagesView(model: model)
        case .features: OnboardingFeaturesView(model: model)
        case .shortcuts: OnboardingShortcutsView(model: model)
        case .menuBar: OnboardingMenuBarView(model: model)
        case .firstTranslation:
            if let firstTranslation = model.firstTranslation {
                OnboardingFirstTranslationView(model: firstTranslation)
            }
        }
    }

    // MARK: Footer (`.ob-a-foot`)

    private var footer: some View {
        ZStack {
            HStack(spacing: 8) {
                Button(String(localized: "Voltar")) { model.back() }
                    .disabled(!model.flow.canGoBack)
                Spacer()
                // O1 and O2 have no "Pular": O2 is the only mandatory step.
                if model.step.rawValue >= OnboardingStep.features.rawValue {
                    Button(String(localized: "Pular")) { model.skip() }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.tint)
                }
                Button(model.flow.isLastStep ? String(localized: "Concluir") : String(localized: "Continuar")) {
                    model.next()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canContinue)
            }
            StepDots(current: model.step.rawValue, count: model.flow.stepCount)
        }
        .padding(EdgeInsets(top: 14, leading: 20, bottom: 18, trailing: 20))
    }
}

/// `.dots`: 7 pt dots, 7 pt apart; the current one darker.
private struct StepDots: View {
    let current: Int
    let count: Int

    var body: some View {
        HStack(spacing: 7) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? Color.secondary : Color(nsColor: .separatorColor))
                    .frame(width: 7, height: 7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Passo \(current + 1) de \(count)"))
    }
}

/// Step title, `.ob-h`: 22 pt bold.
struct OnboardingTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 22, weight: .bold))
            .tracking(-0.22)
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Step subtitle, `.ob-sub`: 13 pt, secondary.
struct OnboardingSubtitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.system(size: 13))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
    }
}
