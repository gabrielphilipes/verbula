import Testing
import Translate

/// 1b criterion 26: "Seleção em <app>" / "Captura em <app>", or without " em <app>" when the app is unknown.
@Suite("J4 origin label (criterion 26)")
struct OriginLabelTests {
    @Test func selectionAndCaptureNameTheApp() {
        #expect(OriginLabel(origin: .selection, appName: "Safari") == .selection(app: "Safari"))
        #expect(OriginLabel(origin: .capture, appName: "QuickTime Player") == .capture(app: "QuickTime Player"))
    }

    @Test(arguments: [nil, "", "   ", "\n"] as [String?])
    func missingAppDropsTheAppPart(appName: String?) {
        #expect(OriginLabel(origin: .selection, appName: appName) == .selection(app: nil))
        #expect(OriginLabel(origin: .capture, appName: appName) == .capture(app: nil))
    }

    @Test func appNameIsTrimmed() {
        #expect(OriginLabel(origin: .capture, appName: "  Preview ") == .capture(app: "Preview"))
    }

    @Test func typedNeverNamesAnApp() {
        #expect(OriginLabel(origin: .typed, appName: "Safari") == .typed)
        #expect(OriginLabel(origin: .typed, appName: nil) == .typed)
    }
}
