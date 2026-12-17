import Capture
import Foundation
import Testing

/// Q21: the J4-empty "Traduzir a seleção" reads the last app active before Verbula; none → empty P1.
@Suite("Previous app for the J4-empty selection button (criterion 28, Q21)")
struct ActivationHistoryTests {
    let own: pid_t = 100
    let safari = SourceApp(pid: 200, name: "Safari")
    let notes = SourceApp(pid: 300, name: "Notas")

    @Test func nothingActivatedYetMeansNoPreviousApp() {
        let history = ActivationHistory(ownPID: own)
        #expect(history.previousApp(isRunning: { _ in true }) == nil)
    }

    @Test func keepsTheLastOtherAppAndIgnoresVerbula() {
        var history = ActivationHistory(ownPID: own)
        history.activated(safari)
        history.activated(notes)
        history.activated(SourceApp(pid: own, name: "Verbula"))
        #expect(history.previousApp(isRunning: { _ in true }) == notes)
    }

    @Test func onlyVerbulaActivatedMeansNoPreviousApp() {
        var history = ActivationHistory(ownPID: own)
        history.activated(SourceApp(pid: own, name: "Verbula"))
        #expect(history.previousApp(isRunning: { _ in true }) == nil)
    }

    @Test func aQuitAppIsNotChosen() {
        var history = ActivationHistory(ownPID: own)
        history.activated(safari)
        #expect(history.previousApp(isRunning: { $0 != safari.pid }) == nil)

        history.activated(notes)
        history.terminated(pid: notes.pid)
        #expect(history.previousApp(isRunning: { _ in true }) == nil)
    }

    @Test func terminatingAnotherAppKeepsTheLastOne() {
        var history = ActivationHistory(ownPID: own)
        history.activated(safari)
        history.terminated(pid: notes.pid)
        #expect(history.previousApp(isRunning: { _ in true }) == safari)
    }
}
