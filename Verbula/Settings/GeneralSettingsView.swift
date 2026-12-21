import Capture
import Study
import SwiftUI
import Translate

/// What A1 shows and does: "Abrir ao iniciar a sessão" through `LoginItemRule` (criteria 47, 27,
/// 28), "Rever o onboarding" (criterion 48), and since 3a the menu bar counter (criterion 18) and
/// the daily reminder with its time (criteria 34–36).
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
    /// 3a: the A1 settings of door 4 (set by `AppShell`; observable, so the view follows them).
    @ObservationIgnored var reviews: ReviewCenter?
    /// 3a: the daily reminder and the notification permission (set by `AppShell`).
    @ObservationIgnored var reminder: ReminderScheduler?

    init(loginItems: LoginItemRule) {
        self.loginItems = loginItems
        opensAtLogin = loginItems.isOn
    }

    /// Criterion 47: applied at once; the switch shows what the system says afterwards (criterion 28).
    func setOpensAtLogin(_ on: Bool) {
        opensAtLogin = loginItems.apply(on)
    }

    /// Criterion 47: read again whenever the settings window becomes active; 3a criterion 36: the
    /// notification permission too (back from System Settings), never asking.
    func refresh() {
        opensAtLogin = loginItems.isOn
        if let reminder { Task { await reminder.refreshPermission() } }
    }

    // MARK: 3a (criteria 18, 34–36)

    /// "Mostrar o contador no ícone" (`menuBar.showsCounter`, default on).
    var showsCounter: Bool {
        guard let reviews else { return ReviewSettings.Default.showsMenuBarCounter }
        _ = reviews.settingsRevision
        return reviews.settings.showsMenuBarCounter
    }

    func setShowsCounter(_ on: Bool) {
        reviews?.updateSettings { $0.showsMenuBarCounter = on }
    }

    /// "Lembrete diário": on while stored on, or while the system answers the request.
    var remindsDaily: Bool { reminder?.showsOn ?? ReviewSettings.Default.reminderIsOn }

    /// Criterion 35: turning it on asks for the permission (only this gesture asks).
    func setRemindsDaily(_ on: Bool) {
        reminder?.setOn(on)
    }

    /// "Horário" as a time of today, for the picker.
    var reminderTime: Date {
        let minutes = reminder?.minutes ?? ReviewSettings.Default.reminderMinutes
        let start = Calendar.current.startOfDay(for: .now)
        return Calendar.current.date(byAdding: .minute, value: minutes, to: start) ?? start
    }

    func setReminderTime(_ date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        reminder?.setMinutes((parts.hour ?? 0) * 60 + (parts.minute ?? 0))
    }

    /// Criterion 36 (AD-120): the permission is denied.
    var showsNotificationsDenied: Bool { reminder?.showsDeniedLine ?? false }

    func openNotificationSettings() {
        reminder?.openNotificationSettings()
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

/// A1 · Geral (canvas frame `a1-a`, `.doan/canvases/4-settings.html`; criteria 46-48; 3a criteria
/// 18, 34–36: the counter, the daily reminder and its time).
struct GeneralSettingsView: View {
    let model: GeneralSettingsModel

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
                switchRow(
                    title: String(localized: "Mostrar o contador no ícone"),
                    description: String(localized: "Número de cards que vencem hoje, na barra de menus"),
                    isOn: Binding(get: { model.showsCounter }, set: { model.setShowsCounter($0) })
                )
            }
            SettingsSection(String(localized: "Lembrete de revisão")) {
                switchRow(
                    title: String(localized: "Lembrete diário"),
                    description: String(localized: "Uma notificação por dia quando há cards para revisar"),
                    isOn: Binding(get: { model.remindsDaily }, set: { model.setRemindsDaily($0) })
                )
                if model.showsNotificationsDenied {
                    SettingsRowDivider()
                    notificationsDeniedRow
                }
                SettingsRowDivider()
                HStack(spacing: 12) {
                    Text(String(localized: "Horário"))
                        .font(.system(size: 13))
                        .frame(maxWidth: .infinity, alignment: .leading)
                    // `.field` of the canvas: a bordered box with the time (24 h in pt-BR).
                    DatePicker(
                        String(localized: "Horário"),
                        selection: Binding(get: { model.reminderTime }, set: { model.setReminderTime($0) }),
                        displayedComponents: .hourAndMinute
                    )
                    .labelsHidden()
                    .datePickerStyle(.field)
                    .environment(\.locale, LanguageNames.interfaceLocale)
                    .fixedSize()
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

    private func switchRow(title: String, description: String, isOn: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            SettingsRowLabel(title: title, description: description)
            Toggle(title, isOn: isOn)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .settingsRowPadding()
    }

    /// 3a criterion 36 (Q10, AD-120): the notification permission is denied; the button opens the
    /// Notifications pane of System Settings, as the permissions of A5 (`PermissionRow`). Not drawn in
    /// `a1-a` yet (the plan adds the frame, criterion 59).
    private var notificationsDeniedRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 16))
                .foregroundStyle(Color.orange)
                .frame(width: 18, height: 18)
                .accessibilityHidden(true)
            Text(String(localized: "As notificações do Verbula estão desligadas nos Ajustes do Sistema."))
                .font(.system(size: 13))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { model.openNotificationSettings() } label: {
                Text(String(localized: "Abrir Ajustes do Sistema"))
                    .padding(.horizontal, 3)
            }
        }
        .settingsRowPadding()
    }
}
