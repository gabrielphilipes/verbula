import Capture
import SwiftUI
import Translate

/// What A1 shows and does: "Abrir ao iniciar a sessão" through `LoginItemRule` (criteria 47, 27,
/// 28) and "Rever o onboarding" (criterion 48).
@MainActor
@Observable
final class GeneralSettingsModel {
    /// The system's state, on only when `.enabled` (AD-055).
    private(set) var opensAtLogin: Bool
    @ObservationIgnored private let loginItems: LoginItemRule
    /// Opens the onboarding in the review mode (set by `AppShell`).
    @ObservationIgnored var onReviewOnboarding: () -> Void = {}
    /// The active study language's tag (set by `AppShell`); read in the view so it follows a change.
    @ObservationIgnored var activeStudyTag: () -> String? = { nil }

    init(loginItems: LoginItemRule) {
        self.loginItems = loginItems
        opensAtLogin = loginItems.isOn
    }

    /// Criterion 47: applied at once; the switch shows what the system says afterwards (criterion 28).
    func setOpensAtLogin(_ on: Bool) {
        opensAtLogin = loginItems.apply(on)
    }

    /// Criterion 47: read again whenever the settings window becomes active.
    func refresh() {
        opensAtLogin = loginItems.isOn
    }

    func reviewOnboarding() {
        onReviewOnboarding()
    }

    /// 2b criterion 53 (AD-052, Q14): "seis passos" when the active study language has O6.
    var reviewOnboardingDescription: String {
        FirstTranslation.isShown(studyTag: activeStudyTag())
            ? String(localized: "Mostra de novo os seis passos da primeira abertura")
            : String(localized: "Mostra de novo os cinco passos da primeira abertura")
    }
}

/// A1 · Geral (canvas frame `a1-a`, `.doan/canvases/4-settings.html`; criteria 46-48). The counter,
/// the daily reminder and its time are disabled with the PRD defaults until phase 3 (AD-013).
struct GeneralSettingsView: View {
    let model: GeneralSettingsModel

    /// PRD default of the reminder time.
    private static let reminderTimeText = (Calendar.current.date(from: DateComponents(hour: 19, minute: 0)) ?? .now)
        .formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(LanguageNames.interfaceLocale))

    var body: some View {
        VStack(alignment: .leading, spacing: SettingsForm.blockSpacing) {
            SettingsSection(String(localized: "Inicialização")) {
                HStack(spacing: 12) {
                    Text(String(localized: "Abrir ao iniciar a sessão"))
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Toggle(
                        String(localized: "Abrir ao iniciar a sessão"),
                        isOn: Binding(get: { model.opensAtLogin }, set: { model.setOpensAtLogin($0) })
                    )
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .controlSize(.small)
                }
                .frame(minHeight: 22)
                .settingsRowPadding()
                SettingsRowDivider()
                disabledSwitchRow(
                    title: String(localized: "Mostrar o contador no ícone"),
                    description: String(localized: "Número de cards que vencem hoje, na barra de menus"),
                    isOn: true
                )
            }
            SettingsSection(String(localized: "Lembrete de revisão")) {
                disabledSwitchRow(
                    title: String(localized: "Lembrete diário"),
                    description: String(localized: "Uma notificação por dia quando há cards para revisar"),
                    isOn: false
                )
                SettingsRowDivider()
                HStack(spacing: 12) {
                    Text(String(localized: "Horário"))
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // `.field` of the canvas: an 80 pt bordered box, the time centred. Phase 3 makes it
                    // editable (AD-013); until then it only shows the PRD default.
                    TextField(String(localized: "Horário"), text: .constant(Self.reminderTimeText))
                        .labelsHidden()
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.center)
                        .frame(width: 80)
                        .disabled(true)
                }
                .frame(minHeight: 22)
                .settingsRowPadding()
            }
            SettingsSection(String(localized: "Primeiros passos")) {
                HStack(spacing: 12) {
                    SettingsRowLabel(
                        title: String(localized: "Rever o onboarding"),
                        description: model.reviewOnboardingDescription
                    )
                    Button(String(localized: "Abrir…")) { model.reviewOnboarding() }
                        .accessibilityHint(model.reviewOnboardingDescription)
                }
                .settingsRowPadding()
            }
        }
        .padding(SettingsForm.padding)
        .frame(width: SettingsForm.width, alignment: .topLeading)
    }

    /// A switch of phase 3: shown with its default, without action (AD-013).
    private func disabledSwitchRow(title: String, description: String, isOn: Bool) -> some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: title, description: description)
            Toggle(title, isOn: .constant(isOn))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(true)
        }
        .settingsRowPadding()
    }
}
