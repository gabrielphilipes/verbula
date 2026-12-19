import Capabilities
import Foundation
import Testing
@testable import Translate

/// `TranslationController.setPair(_:)` (criteria 33, 34 at the rule level; S3 wires the UI) and the
/// canonical tags of the history (criterion 59).
@MainActor
@Suite("Active pair switch and canonical history tags (criteria 33, 34, 59)")
struct PairSwitchTests {
    let provider = FakeProvider()
    let clock = TestClock()
    let store: HistoryStore

    init() throws {
        store = HistoryStore(container: try HistoryStoreLocation.makeInMemoryContainer())
    }

    func controller(_ pair: LanguagePair) -> (TranslationController, HistoryRecorder) {
        let controller = TranslationController(
            pair: pair, provider: provider, detector: DirectionDetector(), clock: clock,
            capabilities: FakeSystem().capabilities
        )
        return (controller, HistoryRecorder(controller: controller, store: store))
    }

    static let systemPortuguese = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "en"))
    static let spanish = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "es"))

    private func pasteAndTranslate(_ controller: TranslationController, _ text: String, _ translation: String) async {
        let index = provider.calls.count
        controller.textChanged(text, pasted: true)
        #expect(await eventually { provider.calls.count == index + 1 })
        provider.respond(index, with: .success(translation))
        #expect(await eventually { controller.translation == translation })
    }

    // Criterion 33
    @Test func switchingRecordsTheCompletedTranslationFirst() async {
        let (controller, recorder) = controller(Self.systemPortuguese)
        await pasteAndTranslate(controller, "The rollout was delayed.", "O lançamento atrasou.")
        controller.setPair(Self.spanish)
        #expect(store.entries.count == 1)
        #expect(store.entries.first?.sourceLanguage == "en")
        #expect(store.entries.first?.targetLanguage == "pt-BR")
        // Criterion 34: the panel is empty and uses the new pair.
        #expect(controller.pair == Self.spanish)
        #expect(controller.sourceText.isEmpty)
        #expect(controller.translation == nil)
        #expect(controller.direction == Self.spanish.fromStudy)
        _ = recorder
    }

    // Criterion 34
    @Test func lateAnswerOfTheOldPairIsDropped() async {
        let (controller, recorder) = controller(Self.systemPortuguese)
        controller.textChanged("Hello", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        controller.setPair(Self.spanish)
        provider.respond(0, with: .success("Olá"))
        await settle()
        #expect(controller.translation == nil)
        #expect(!recorder.recordCurrent())
        #expect(store.entries.isEmpty)
    }

    @Test func samePairChangesNothing() async {
        let (controller, _) = controller(Self.systemPortuguese)
        await pasteAndTranslate(controller, "Hello", "Olá")
        controller.setPair(Self.systemPortuguese)
        #expect(controller.translation == "Olá")
        #expect(store.entries.isEmpty)
    }

    // Criterion 59
    @Test func systemPortugueseIsRecordedAsPtBR() async {
        let (controller, recorder) = controller(Self.systemPortuguese)
        await pasteAndTranslate(controller, "Hello", "Olá")
        recorder.recordCurrent()
        #expect(store.entries.first?.sourceLanguage == "en")
        #expect(store.entries.first?.targetLanguage == "pt-BR")
    }

    @Test func chineseScriptsAreRecordedApart() async {
        let traditional = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "zh-TW"))
        let (controller, recorder) = controller(traditional)
        controller.chooseDirection(traditional.fromNative)
        await pasteAndTranslate(controller, "Olá", "你好")
        recorder.recordCurrent()
        #expect(store.entries.first?.targetLanguage == "zh-Hant")

        let simplified = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "zh"))
        controller.setPair(simplified)
        controller.chooseDirection(simplified.fromNative)
        await pasteAndTranslate(controller, "Bom dia", "早上好")
        recorder.recordCurrent()
        #expect(store.entries.map(\.targetLanguage) == ["zh-Hans", "zh-Hant"])

        #expect(HistoryList.entries(store.entries, in: traditional).map(\.sourceText) == ["Olá"])
        #expect(HistoryList.entries(store.entries, in: simplified).map(\.sourceText) == ["Bom dia"])
    }

    @Test func recordsBefore1cBelongToTheSystemPortuguesePair() {
        let old = [
            HistoryEntry(sourceText: "a", translatedText: "b", sourceLanguage: "en", targetLanguage: "pt-BR",
                         origin: .typed, createdAt: .now),
            HistoryEntry(sourceText: "c", translatedText: "d", sourceLanguage: "pt-BR", targetLanguage: "en",
                         origin: .typed, createdAt: .now),
            HistoryEntry(sourceText: "e", translatedText: "f", sourceLanguage: "pt-PT", targetLanguage: "en",
                         origin: .typed, createdAt: .now),
        ]
        #expect(HistoryList.entries(old, in: Self.systemPortuguese).map(\.sourceText) == ["a", "c"])
    }
}
