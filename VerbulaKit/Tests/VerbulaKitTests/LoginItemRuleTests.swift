import Capture
import Testing

@MainActor
final class FakeLoginItems: LoginItemService {
    var status: LoginItemStatus
    /// Status after a successful `register()`.
    var statusAfterRegister: LoginItemStatus = .enabled
    var registerFails = false
    private(set) var calls: [String] = []

    init(status: LoginItemStatus = .notRegistered) {
        self.status = status
    }

    func register() throws {
        calls.append("register")
        if registerFails { throw FakeError() }
        status = statusAfterRegister
    }

    func unregister() throws {
        calls.append("unregister")
        guard status != .notRegistered else { throw FakeError() }
        status = .notRegistered
    }

    func openSystemSettingsLoginItems() {
        calls.append("openSettings")
    }
}

/// Must never "Iniciar sozinho sem querer" (AD-055): criteria 24, 25, 27-29, 47.
@MainActor
@Suite("LoginItemRule (criteria 24, 25, 27-29)")
struct LoginItemRuleTests {
    @Test func devBuildStartsOffReleaseOn() {
        #expect(!LoginItemRule.defaultOn(bundleIdentifier: "io.github.gabrielphilipes.verbula.dev"))
        #expect(LoginItemRule.defaultOn(bundleIdentifier: "io.github.gabrielphilipes.verbula"))
        #expect(LoginItemRule.defaultOn(bundleIdentifier: "io.github.gabrielphilipes.verbula.develop"))
        #expect(LoginItemRule.defaultOn(bundleIdentifier: nil))
    }

    @Test func onlyEnabledShowsOn() {
        for (status, on) in [(LoginItemStatus.enabled, true), (.notRegistered, false), (.requiresApproval, false), (.notFound, false)] {
            #expect(LoginItemRule(service: FakeLoginItems(status: status)).isOn == on)
        }
    }

    @Test func concludeWithTheSwitchOnRegistersOnce() {
        let service = FakeLoginItems()
        LoginItemRule(service: service).onboardingEnded(concluded: true, switchOn: true)
        #expect(service.calls == ["register"])
        #expect(service.status == .enabled)
    }

    @Test func concludeWithTheSwitchOffUnregistersAndNeverRegisters() {
        for start in [LoginItemStatus.enabled, .notRegistered] {
            let service = FakeLoginItems(status: start)
            LoginItemRule(service: service).onboardingEnded(concluded: true, switchOn: false)
            #expect(service.calls == ["unregister"])
            #expect(service.status == .notRegistered)
        }
    }

    @Test func skipTouchesNothing() {
        for on in [true, false] {
            let service = FakeLoginItems()
            LoginItemRule(service: service).onboardingEnded(concluded: false, switchOn: on)
            #expect(service.calls.isEmpty)
        }
    }

    @Test func failedRegisterShowsOffAndOpensLoginItems() {
        let service = FakeLoginItems()
        service.registerFails = true
        #expect(LoginItemRule(service: service).apply(true) == false)
        #expect(service.calls == ["register", "openSettings"])
    }

    @Test func requiresApprovalShowsOffAndOpensLoginItems() {
        let service = FakeLoginItems()
        service.statusAfterRegister = .requiresApproval
        #expect(LoginItemRule(service: service).apply(true) == false)
        #expect(service.calls == ["register", "openSettings"])
    }

    @Test func applyReturnsWhatTheSwitchShows() {
        let service = FakeLoginItems()
        let rule = LoginItemRule(service: service)
        #expect(rule.apply(true))
        #expect(!rule.apply(false))
        #expect(service.calls == ["register", "unregister"])
    }
}
