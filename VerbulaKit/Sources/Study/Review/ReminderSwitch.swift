import Foundation

/// The notification permission as the reminder sees it (mapped by the app from
/// `UNAuthorizationStatus`: `.notDetermined` → `notDetermined`; `.denied` → `denied`;
/// `.authorized`, `.provisional`, `.ephemeral` → `allowed`).
public enum NotificationPermission: Sendable, Equatable {
    case notDetermined
    case denied
    case allowed
}

/// What the "Lembrete diário" switches (A1, O5) do with the notification permission
/// (S5, criteria 35, 36, 42, Must never "Notificação indevida", AD-120).
///
/// - Only turning the switch on asks for the permission, and only when the system has not decided
///   yet (criterion 35): opening the app, A1 or O5 never prompts.
/// - Denied, now or before, the switch goes back off and A1 shows the denied line (criterion 36).
/// - The reminder is scheduled only while the switch is on and the permission allowed.
public enum ReminderSwitch {
    /// The result of turning the switch on.
    public enum TurnOn: Sendable, Equatable {
        /// The system has not decided: call `requestAuthorization`, then `afterRequest(granted:stillWanted:)`.
        case requestPermission
        /// Allowed already: store `reminder.isOn = true`.
        case on
        /// Denied already: store `reminder.isOn = false`; A1 shows the denied line.
        case denied
    }

    public static func turnOn(permission: NotificationPermission) -> TurnOn {
        switch permission {
        case .notDetermined: .requestPermission
        case .allowed: .on
        case .denied: .denied
        }
    }

    /// The value to store in `reminder.isOn` once the system answered (or the permission was read):
    /// on only if allowed **and** the switch is still wanted on. Turned off while the system prompt was
    /// up, a later "Allow" must not turn the reminder back on.
    public static func afterRequest(granted: Bool, stillWanted: Bool) -> Bool {
        granted && stillWanted
    }

    /// Whether the reminder is scheduled: the switch on and the permission allowed. On with the
    /// permission not decided (never asked) schedules nothing and never asks.
    public static func schedules(isOn: Bool, permission: NotificationPermission) -> Bool {
        isOn && permission == .allowed
    }

    /// Criterion 36: the switch is on but the permission was denied (in System Settings after it was
    /// turned on): store `reminder.isOn = false`, so the switch shows off.
    public static func turnsOff(isOn: Bool, permission: NotificationPermission) -> Bool {
        isOn && permission == .denied
    }

    /// A1 shows "As notificações do Verbula estão desligadas nos Ajustes do Sistema." with "Abrir
    /// Ajustes do Sistema" while the permission is denied (AD-120). The permission is only ever asked
    /// by turning a reminder switch on, so a denied permission always comes from the author.
    public static func showsDeniedLine(permission: NotificationPermission) -> Bool {
        permission == .denied
    }

    /// Criterion 42: the onboarding stores the O5 switch only when it is concluded ("Concluir", or
    /// "Continuar" before O6), as the login item; "Pular" leaves `reminder.isOn` as it is.
    /// Returns the value to apply, or `nil` to leave it.
    public static func onboardingEnded(concluded: Bool, switchOn: Bool) -> Bool? {
        concluded ? switchOn : nil
    }
}
