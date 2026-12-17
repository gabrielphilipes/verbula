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
        #expect(LastOtherApp(ownPID: Self.verbula).app == nil)
    }

    @Test func keepsTheLastOtherApp() {
        var last = LastOtherApp(ownPID: Self.verbula)
        last.didActivate(Self.safari)
        last.didActivate(Self.textEdit)
        #expect(last.app == Self.textEdit)
    }

    /// Services activates Verbula before handing the text: Safari stays the source.
    @Test func ignoresVerbulasOwnActivation() {
        var last = LastOtherApp(ownPID: Self.verbula)
        last.didActivate(Self.safari)
        last.didActivate(SourceApp(pid: Self.verbula, name: "Verbula Dev"))
        #expect(last.app == Self.safari)
    }

    @Test func ignoresVerbulaAtLaunchToo() {
        var last = LastOtherApp(ownPID: Self.verbula)
        last.didActivate(SourceApp(pid: Self.verbula, name: "Verbula"))
        #expect(last.app == nil)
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
