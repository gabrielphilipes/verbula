import SwiftUI

/// O1 · Boas-vindas (frame `o1-a`, criterion 1).
struct OnboardingWelcomeView: View {
    var body: some View {
        VStack(spacing: 0) {
            WelcomeAppIcon()
            OnboardingTitle(String(localized: "Boas-vindas ao Verbula"))
                .padding(.top, 14)
                .padding(.bottom, 6)
            OnboardingSubtitle(String(localized: "Cada tradução vira material de estudo."))
                .padding(.bottom, 18)
            HStack(alignment: .top, spacing: 14) {
                cycleStep(OnboardingGlyph(symbol: .translate), title: String(localized: "Traduza"),
                          text: String(localized: "o que você está lendo"))
                // The line break is the canvas's: SwiftUI moves a lone last word down a line.
                cycleStep(Image(systemName: "bookmark"), title: String(localized: "Guarde"),
                          text: String(localized: "as palavras que quer\naprender"))
                cycleStep(Image(systemName: "arrow.triangle.2.circlepath"), title: String(localized: "Revise"),
                          text: String(localized: "no momento certo"))
            }
            Label(String(localized: "Tudo roda no seu Mac, sem conta."), systemImage: "lock")
                .labelStyle(PrivacyLabelStyle())
                .padding(.top, 20)
        }
    }

    /// `.cycle-a > div`: a 40 pt tinted tile, the verb and what it applies to, 140 pt wide.
    private func cycleStep(_ icon: some View, title: String, text: String) -> some View {
        VStack(spacing: 4) {
            icon
                .font(.system(size: 17))
                .foregroundStyle(.tint)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
            Text(text)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineSpacing(1)
        }
        .frame(width: 140)
        .accessibilityElement(children: .combine)
    }
}

/// `.privacy`: 12 pt, secondary, the lock 6 pt before the text.
private struct PrivacyLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.font(.system(size: 12))
            configuration.title.font(.system(size: 12))
        }
        .foregroundStyle(.secondary)
    }
}

/// `.app-icon.l`: the Verbula mark, 96 pt, the brand gradient and the serif "V" of the menu bar.
private struct WelcomeAppIcon: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 22, style: .continuous)
            .fill(LinearGradient(
                stops: [
                    .init(color: Color(red: 0x7A / 255, green: 0x6C / 255, blue: 0xF0 / 255), location: 0),
                    .init(color: .brand, location: 0.6),
                    .init(color: Color(red: 0x3F / 255, green: 0x30 / 255, blue: 0xB8 / 255), location: 1),
                ],
                // 155°: from the top, slightly left, to the bottom right.
                startPoint: UnitPoint(x: 0.29, y: 0.05),
                endPoint: UnitPoint(x: 0.71, y: 0.95)
            ))
            .frame(width: 96, height: 96)
            .overlay {
                Text(verbatim: "V")
                    .font(.system(size: 56, weight: .semibold, design: .serif))
                    .foregroundStyle(.white)
            }
            .shadow(color: Color(red: 0x3F / 255, green: 0x30 / 255, blue: 0xB8 / 255).opacity(0.35), radius: 6, y: 4)
            .accessibilityHidden(true)
    }
}
