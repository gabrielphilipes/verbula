import Foundation

/// The login item status, as `SMAppService.Status` reports it.
public enum LoginItemStatus: Sendable, Equatable {
    case enabled
    case notRegistered
    /// Turned off by the author in System Settings › Login Items.
    case requiresApproval
    case notFound
}

/// "Abrir ao iniciar a sessão" as the system sees it (`SMAppService.mainApp` in the app).
@MainActor
public protocol LoginItemService: AnyObject {
    var status: LoginItemStatus { get }
    func register() throws
    func unregister() throws
    /// System Settings › General › Login Items.
    func openSystemSettingsLoginItems()
}

/// "Abrir ao iniciar a sessão" in O5 and A1 (AD-055, Must never "Iniciar sozinho sem querer",
/// criteria 24, 25, 27-29, 47): `register()` only with the switch on, `unregister()` with it off.
@MainActor
public struct LoginItemRule {
    private let service: any LoginItemService

    public init(service: any LoginItemService) {
        self.service = service
    }

    /// Criterion 29: the first-run O5 starts on in the release build and off in the Dev build
    /// (bundle ending in `.dev`), so Xcode never leaves a "Verbula Dev" opening at login.
    public static func defaultOn(bundleIdentifier: String?) -> Bool {
        !(bundleIdentifier ?? "").hasSuffix(".dev")
    }

    /// Criteria 24, 47: the switch shows the system's state, on only when `.enabled`.
    public var isOn: Bool {
        service.status == .enabled
    }

    /// Criteria 27, 28: applies the switch and returns what it shows afterwards. On: `register()`;
    /// when it fails or needs approval, System Settings › Login Items opens and the switch is off.
    /// Off: `unregister()`.
    @discardableResult
    public func apply(_ on: Bool) -> Bool {
        if on {
            do {
                try service.register()
            } catch {
                service.openSystemSettingsLoginItems()
                return false
            }
            if service.status == .requiresApproval {
                service.openSystemSettingsLoginItems()
                return false
            }
            return isOn
        }
        // Not registered already: the system may answer with an error; the state is what counts.
        try? service.unregister()
        return isOn
    }

    /// Criteria 25, 27: O5 "Concluir" applies the switch; "Pular" leaves the login item as it is.
    public func onboardingEnded(concluded: Bool, switchOn: Bool) {
        guard concluded else { return }
        apply(switchOn)
    }
}
