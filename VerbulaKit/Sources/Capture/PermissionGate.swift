import Foundation

/// A system permission a gesture needs before it can run (P5, criteria 9 and 18).
public enum Permission: String, Sendable, CaseIterable {
    /// Reading the selection of another app (⌃⌥S): AX and the simulated ⌘C.
    case accessibility
    /// Capturing an area of the screen (⌃⌥C, phase 1b S3).
    case screenRecording
}

/// Which P5 state to show while the permission is missing (D7).
public enum PermissionPromptState: Sendable, Equatable {
    /// "Primeiro uso do atalho de seleção" / "Primeira captura".
    case firstUse
    /// "Permissão negada": the author already opened System Settings from P5 at least once.
    case denied
}

/// What a gesture does after the gate.
public enum GateDecision: Sendable, Equatable {
    /// The permission is granted: run the gesture.
    case run
    /// The permission is missing: show P5 in this state and do nothing else.
    case prompt(PermissionPromptState)
}

/// Reads whether the system granted a permission, without asking for it.
@MainActor
public protocol PermissionChecking: AnyObject {
    func isGranted(_ permission: Permission) -> Bool
}

/// Remembers whether the author clicked "Abrir Ajustes do Sistema" in P5 (D7).
@MainActor
public protocol PermissionPromptMemory: AnyObject {
    func hasOpenedSystemSettings(for permission: Permission) -> Bool
    func rememberOpenedSystemSettings(for permission: Permission)
}

/// `PermissionPromptMemory` kept in `UserDefaults`, one boolean per permission
/// (`permissionPrompt.openedSystemSettings.<permission>`).
@MainActor
public final class UserDefaultsPromptMemory: PermissionPromptMemory {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func key(for permission: Permission) -> String {
        "permissionPrompt.openedSystemSettings.\(permission.rawValue)"
    }

    public func hasOpenedSystemSettings(for permission: Permission) -> Bool {
        defaults.bool(forKey: Self.key(for: permission))
    }

    public func rememberOpenedSystemSettings(for permission: Permission) {
        defaults.set(true, forKey: Self.key(for: permission))
    }
}

/// Decides between running a gesture and showing P5 (Shape 2 and 6, criteria 9 and 18, D7).
/// The permission is read again on every gesture, so a permission granted in System Settings works
/// on the next press without reopening the app (criterion 10).
@MainActor
public final class PermissionGate {
    private let checker: any PermissionChecking
    private let memory: any PermissionPromptMemory

    public init(checker: any PermissionChecking, memory: any PermissionPromptMemory) {
        self.checker = checker
        self.memory = memory
    }

    public func decide(_ permission: Permission) -> GateDecision {
        if checker.isGranted(permission) { return .run }
        return .prompt(memory.hasOpenedSystemSettings(for: permission) ? .denied : .firstUse)
    }

    public func isGranted(_ permission: Permission) -> Bool {
        checker.isGranted(permission)
    }

    /// "Abrir Ajustes do Sistema" was clicked in P5: from now on, while the permission is missing,
    /// P5 shows "Permissão negada".
    public func didOpenSystemSettings(for permission: Permission) {
        memory.rememberOpenedSystemSettings(for: permission)
    }
}
