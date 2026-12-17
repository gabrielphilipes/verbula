import Foundation
import Testing
@testable import Capture

@Suite("Services: source app and focus on close (criteria 12, 13)")
struct ServicesFocusTests {
    static let verbula: pid_t = 100
    static let safari = SourceApp(pid: 200, name: "Safari")
    static let textEdit = SourceApp(pid: 300, name: "TextEdit")

    /// Services opened Verbula: no app before it is known, `sourceAppName` stays empty.
    @Test func noAppAtLaunch() {
        #expect(ActivationHistory(ownPID: Self.verbula).lastOtherApp == nil)
    }

    @Test func keepsTheLastOtherApp() {
        var last = ActivationHistory(ownPID: Self.verbula)
        last.activated(Self.safari)
        last.activated(Self.textEdit)
        #expect(last.lastOtherApp == Self.textEdit)
    }

    /// Services activates Verbula before handing the text: Safari stays the source.
    @Test func ignoresVerbulasOwnActivation() {
        var last = ActivationHistory(ownPID: Self.verbula)
        last.activated(Self.safari)
        last.activated(SourceApp(pid: Self.verbula, name: "Verbula Dev"))
        #expect(last.lastOtherApp == Self.safari)
    }

    @Test func ignoresVerbulaAtLaunchToo() {
        var last = ActivationHistory(ownPID: Self.verbula)
        last.activated(SourceApp(pid: Self.verbula, name: "Verbula"))
        #expect(last.lastOtherApp == nil)
    }

    /// Services, no other Verbula window: hide, so macOS reactivates the previous app.
    @Test func serviceWithoutWindowsHides() {
        let focus = PanelCloseFocus.decide(
            openedByService: true, appIsActive: true, otherWindowVisible: false, hasPreviousApp: false
        )
        #expect(focus == .hideApp)
        #expect(PanelCloseFocus.decide(
            openedByService: true, appIsActive: true, otherWindowVisible: false, hasPreviousApp: true
        ) == .hideApp)
    }

    /// A Verbula window is open (J4, P5, Ajustes): hiding would hide it too.
    @Test func serviceWithAWindowDoesNotHide() {
        #expect(PanelCloseFocus.decide(
            openedByService: true, appIsActive: true, otherWindowVisible: true, hasPreviousApp: false
        ) == .keep)
        #expect(PanelCloseFocus.decide(
            openedByService: true, appIsActive: true, otherWindowVisible: true, hasPreviousApp: true
        ) == .activatePrevious)
    }

    @Test func inactiveAppKeepsEverything() {
        #expect(PanelCloseFocus.decide(
            openedByService: true, appIsActive: false, otherWindowVisible: false, hasPreviousApp: true
        ) == .keep)
        #expect(PanelCloseFocus.decide(
            openedByService: false, appIsActive: false, otherWindowVisible: false, hasPreviousApp: true
        ) == .keep)
    }

    /// ⌃⌥T / ⌃⌥S: phase 1a behavior, never hide.
    @Test func shortcutsKeepPhase1aFocus() {
        #expect(PanelCloseFocus.decide(
            openedByService: false, appIsActive: true, otherWindowVisible: false, hasPreviousApp: true
        ) == .activatePrevious)
        #expect(PanelCloseFocus.decide(
            openedByService: false, appIsActive: true, otherWindowVisible: false, hasPreviousApp: false
        ) == .keep)
    }
}
