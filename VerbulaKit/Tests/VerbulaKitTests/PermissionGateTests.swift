import Foundation
import Testing
@testable import Capture

@MainActor
final class FakePermissions: PermissionChecking {
    var granted: Set<Permission> = []
    func isGranted(_ permission: Permission) -> Bool { granted.contains(permission) }
}

@MainActor
@Suite("Permission gate (criteria 9, 10; D7)")
struct PermissionGateTests {
    let permissions = FakePermissions()
    let defaults: UserDefaults
    let gate: PermissionGate

    init() {
        defaults = UserDefaults(suiteName: "PermissionGateTests-\(UUID().uuidString)")!
        gate = PermissionGate(checker: permissions, memory: UserDefaultsPromptMemory(defaults: defaults))
    }

    @Test func grantedRuns() {
        permissions.granted = [.accessibility]
        #expect(gate.decide(.accessibility) == .run)
    }

    /// First ⌃⌥S without Accessibility → "Primeiro uso"; still "Primeiro uso" until
    /// "Abrir Ajustes do Sistema" is clicked once (D7).
    @Test func missingShowsFirstUseUntilSettingsWereOpened() {
        #expect(gate.decide(.accessibility) == .prompt(.firstUse))
        #expect(gate.decide(.accessibility) == .prompt(.firstUse))
        gate.didOpenSystemSettings(for: .accessibility)
        #expect(gate.decide(.accessibility) == .prompt(.denied))
        #expect(gate.decide(.accessibility) == .prompt(.denied))
    }

    /// Criterion 10: the permission is read on every gesture, no reopening needed.
    @Test func grantingLaterRunsOnTheNextGesture() {
        gate.didOpenSystemSettings(for: .accessibility)
        #expect(gate.decide(.accessibility) == .prompt(.denied))
        permissions.granted = [.accessibility]
        #expect(gate.decide(.accessibility) == .run)
    }

    @Test func eachPermissionHasItsOwnMemory() {
        gate.didOpenSystemSettings(for: .accessibility)
        #expect(gate.decide(.screenRecording) == .prompt(.firstUse))
        permissions.granted = [.screenRecording]
        #expect(gate.decide(.screenRecording) == .run)
        #expect(gate.decide(.accessibility) == .prompt(.denied))
    }

    /// D7: the memory survives a relaunch (persisted in `UserDefaults`).
    @Test func memoryIsPersisted() {
        gate.didOpenSystemSettings(for: .accessibility)
        let relaunched = PermissionGate(checker: permissions, memory: UserDefaultsPromptMemory(defaults: defaults))
        #expect(relaunched.decide(.accessibility) == .prompt(.denied))
        #expect(UserDefaultsPromptMemory.key(for: .accessibility) == "permissionPrompt.openedSystemSettings.accessibility")
    }
}
