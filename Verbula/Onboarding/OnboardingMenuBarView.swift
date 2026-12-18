import SwiftUI

/// O5 · Barra de menus (frame `o5-a`, criteria 23-25): a picture of the menu bar, what the icon is
/// for, "Abrir ao iniciar a sessão" (applied by "Concluir", `LoginItemRule`) and the daily reminder,
/// disabled and off until phase 3 (AD-013). The container shows "Pular" and "Concluir".
struct OnboardingMenuBarView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        VStack(spacing: 0) {
            OnboardingTitle(String(localized: "O Verbula fica na barra de menus"))
                .padding(.top, 2)
                .padding(.bottom, 6)
            MenuBarPicture()
                .padding(.top, 8)
                .padding(.bottom, 14)
            OnboardingSubtitle(String(localized: "O número ao lado do ícone mostra quantas palavras vencem para revisão hoje. Clique no ícone para traduzir, capturar, revisar e trocar o idioma de estudo."))
                .frame(maxWidth: 420)
                .padding(.bottom, 18)
            SettingsBox {
                HStack(spacing: 12) {
                    Text(String(localized: "Abrir ao iniciar a sessão"))
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Toggle(String(localized: "Abrir ao iniciar a sessão"), isOn: $model.opensAtLogin)
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
                .frame(minHeight: 22)
                .settingsRowPadding()
                SettingsRowDivider()
                HStack(spacing: 12) {
                    SettingsRowLabel(
                        title: String(localized: "Lembrete diário de revisão"),
                        description: String(localized: "Ao ligar, o macOS pede permissão para notificações.")
                    )
                    // AD-013: phase 3.
                    Toggle(String(localized: "Lembrete diário de revisão"), isOn: .constant(false))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .disabled(true)
                }
                .settingsRowPadding()
            }
            .frame(width: 400)
        }
    }
}

/// `.mb-mock`: 440 pt, the desktop gradient and a 24 pt menu bar with the Verbula item among others.
/// An illustration: the counter and the date are the canvas's.
private struct MenuBarPicture: View {
    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "text.bubble")
                .foregroundStyle(.secondary)
            HStack(spacing: 4) {
                OnboardingGlyph(symbol: .translate, size: 14)
                Text(verbatim: "12").fontWeight(.semibold)
            }
            .padding(.vertical, 1)
            .padding(.horizontal, 6)
            .background(Color.black.opacity(0.12), in: RoundedRectangle(cornerRadius: 4))
            Image(systemName: "globe")
                .foregroundStyle(.secondary)
            Text(verbatim: "Ter 16 dez 9:41")
        }
        .font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 14)
        .frame(width: 440, height: 24, alignment: .trailing)
        .background(Color.white.opacity(0.55))
        .background(LinearGradient(
            colors: [Color(red: 0xC9 / 255, green: 0xCF / 255, blue: 0xD8 / 255), Color(red: 0xAE / 255, green: 0xB7 / 255, blue: 0xC4 / 255)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        ))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityHidden(true)
    }
}
