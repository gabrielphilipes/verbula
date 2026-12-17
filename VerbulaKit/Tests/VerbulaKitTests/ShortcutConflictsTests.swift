import Testing
@testable import Capture

/// Carbon values used by the shortcut package (`kVK_*`, `controlKey`, `optionKey`, `cmdKey`).
private enum Carbon {
    static let s = 1, c = 8, t = 17, k = 40, space = 49
    static let cmd = 256, option = 2048, control = 4096
}

private func keys(_ code: Int, _ modifiers: Int) -> ShortcutKeys {
    ShortcutKeys(carbonKeyCode: code, carbonModifiers: modifiers)
}

@Suite("Shortcut conflicts (criterion 31, Q22)")
struct ShortcutConflictsTests {
    /// The AD-014 defaults: ⌃⌥T, ⌃⌥S, ⌃⌥C.
    let defaults: [ShortcutAction: ShortcutKeys] = [
        .openPanel: keys(Carbon.t, Carbon.control | Carbon.option),
        .translateSelection: keys(Carbon.s, Carbon.control | Carbon.option),
        .captureScreen: keys(Carbon.c, Carbon.control | Carbon.option),
    ]

    @Test func anotherVerbulaShortcutIsRefusedAndNamed() {
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.s, Carbon.control | Carbon.option),
            recordingFor: .captureScreen,
            current: { defaults[$0] }
        )
        #expect(owner == .translateSelection)
    }

    @Test func freeCombinationIsAccepted() {
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.k, Carbon.control | Carbon.option),
            recordingFor: .captureScreen,
            current: { defaults[$0] }
        )
        #expect(owner == nil)
    }

    /// ⌘Space belongs to Spotlight: the package's own alert handles it, not this rule.
    @Test func systemShortcutIsLeftToThePackage() {
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.space, Carbon.cmd),
            recordingFor: .openPanel,
            current: { defaults[$0] }
        )
        #expect(owner == nil)
    }

    @Test func recordingTheSameCombinationAgainIsAccepted() {
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.c, Carbon.control | Carbon.option),
            recordingFor: .captureScreen,
            current: { defaults[$0] }
        )
        #expect(owner == nil)
    }

    /// A cleared shortcut (×) frees its combination for the other rows.
    @Test func clearedShortcutFreesItsCombination() {
        var current = defaults
        current[.translateSelection] = nil
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.s, Carbon.control | Carbon.option),
            recordingFor: .captureScreen,
            current: { current[$0] }
        )
        #expect(owner == nil)
    }

    /// Same key with other modifiers is a different combination.
    @Test func modifiersAreCompared() {
        let owner = ShortcutConflicts.otherAction(
            using: keys(Carbon.s, Carbon.control | Carbon.option | Carbon.cmd),
            recordingFor: .captureScreen,
            current: { defaults[$0] }
        )
        #expect(owner == nil)
    }
}
