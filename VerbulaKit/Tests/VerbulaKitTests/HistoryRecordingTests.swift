import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("History recording (criteria 21, 39)")
struct HistoryRecordingTests {
    let provider = FakeProvider()
    let clock = TestClock()
    let controller: TranslationController
    let store: HistoryStore
    let recorder: HistoryRecorder

    init() throws {
        controller = TranslationController(
            pair: pair, provider: provider, detector: DirectionDetector(), clock: clock
        )
        store = HistoryStore(container: try HistoryStoreLocation.makeInMemoryContainer())
        recorder = HistoryRecorder(controller: controller, store: store)
    }

    /// Pastes `text` (no debounce) and answers its request with `translation`.
    private func pasteAndTranslate(_ text: String, _ translation: String) async {
        let index = provider.calls.count
        controller.textChanged(text, pasted: true)
        #expect(await eventually { provider.calls.count == index + 1 })
        provider.respond(index, with: .success(translation))
        #expect(await eventually { controller.translation == translation })
    }

    /// Types `text` and lets the 500 ms debounce fire, answering with `translation`.
    private func typeAndTranslate(_ text: String, _ translation: String) async {
        let index = provider.calls.count
        controller.textChanged(text, pasted: false)
        #expect(await eventually { clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(500))
        #expect(await eventually { provider.calls.count == index + 1 })
        provider.respond(index, with: .success(translation))
        #expect(await eventually { controller.translation == translation })
    }

    // MARK: Rule

    private func entry(_ text: String, _ direction: TranslationDirection) -> HistoryEntry {
        HistoryEntry(
            sourceText: text, translatedText: "x",
            sourceLanguage: LanguageTag.canonical(direction.source), targetLanguage: LanguageTag.canonical(direction.target),
            origin: .typed, createdAt: .now
        )
    }

    @Test func ruleNothingWithoutACompletedTranslation() {
        #expect(!HistoryRule.shouldRecord(nil, last: nil))
        #expect(!HistoryRule.shouldRecord(nil, last: entry("Hello", pair.fromStudy)))
    }

    @Test func ruleFirstRecord() {
        let hello = CompletedTranslation(sourceText: "Hello", translatedText: "Olá", direction: pair.fromStudy)
        #expect(HistoryRule.shouldRecord(hello, last: nil))
    }

    @Test func ruleSameTextAndDirectionAsLastIsSkipped() {
        let hello = CompletedTranslation(sourceText: "Hello ", translatedText: "Olá", direction: pair.fromStudy)
        #expect(!HistoryRule.shouldRecord(hello, last: entry("Hello", pair.fromStudy)))
    }

    @Test func ruleSameTextOtherDirectionIsNew() {
        let hello = CompletedTranslation(sourceText: "Hello", translatedText: "Hello", direction: pair.fromNative)
        #expect(HistoryRule.shouldRecord(hello, last: entry("Hello", pair.fromStudy)))
    }

    @Test func ruleOtherTextIsNew() {
        let bye = CompletedTranslation(sourceText: "Bye", translatedText: "Tchau", direction: pair.fromStudy)
        #expect(HistoryRule.shouldRecord(bye, last: entry("Hello", pair.fromStudy)))
    }

    // MARK: Triggers with the real controller

    @Test func closingWithoutACompletedTranslationRecordsNothing() async {
        #expect(!recorder.recordCurrent())
        controller.textChanged("Hello", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        #expect(!recorder.recordCurrent()) // still pending
        provider.respond(0, with: .failure(FakeError()))
        #expect(await eventually { controller.failed })
        #expect(!recorder.recordCurrent())
        #expect(store.entries.isEmpty)
    }

    @Test func closingRecordsTheShownTranslation() async {
        await pasteAndTranslate("The rollout was delayed.", "O lançamento atrasou.")
        #expect(recorder.recordCurrent())
        let record = store.entries.first
        #expect(store.entries.count == 1)
        #expect(record?.sourceText == "The rollout was delayed.")
        #expect(record?.translatedText == "O lançamento atrasou.")
        #expect(record?.sourceLanguage == "en")
        #expect(record?.targetLanguage == "pt-BR")
        #expect(record?.origin == .typed)
        #expect(record?.sourceAppName == nil)
    }

    /// Pinned panel: paste A, translate, paste B over it → A recorded at paste, B at close.
    @Test func pastingOverACompletedTranslationRecordsIt() async {
        await pasteAndTranslate("Text A", "Texto A")
        #expect(store.entries.isEmpty)

        controller.textChanged("Text B", pasted: true)
        #expect(store.entries.map(\.sourceText) == ["Text A"])

        #expect(await eventually { provider.calls.count == 2 })
        provider.respond(1, with: .success("Texto B"))
        #expect(await eventually { controller.translation == "Texto B" })
        recorder.recordCurrent() // close
        #expect(store.entries.map(\.sourceText) == ["Text B", "Text A"])
    }

    /// Type "Hello", translate, keep typing to "Hello world" → only "Hello world".
    @Test func typingOverATranslationRecordsOnlyTheFinalText() async {
        await typeAndTranslate("Hello", "Olá")
        controller.textChanged("Hello world", pasted: false)
        #expect(store.entries.isEmpty)
        #expect(!recorder.recordCurrent()) // closing now: "Hello world" is not translated yet

        #expect(await eventually { clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(500))
        #expect(await eventually { provider.calls.count == 2 })
        provider.respond(1, with: .success("Olá mundo"))
        #expect(await eventually { controller.translation == "Olá mundo" })
        recorder.recordCurrent()
        #expect(store.entries.map(\.sourceText) == ["Hello world"])
    }

    /// Copy, then close the same text → one record.
    @Test func copyThenCloseRecordsOnce() async {
        await pasteAndTranslate("Hello", "Olá")
        #expect(recorder.recordCurrent()) // copy
        #expect(!recorder.recordCurrent()) // close
        #expect(store.entries.count == 1)
    }

    /// Closing with the same source text and direction as the last record → nothing;
    /// the same text in the other direction → a new record.
    @Test func dedupeAgainstTheLastRecord() async {
        await pasteAndTranslate("Hello", "Olá")
        recorder.recordCurrent()
        controller.reset()

        await pasteAndTranslate("Hello", "Olá")
        #expect(!recorder.recordCurrent())
        #expect(store.entries.count == 1)

        let other = CompletedTranslation(sourceText: "Hello", translatedText: "Hello", direction: pair.fromNative)
        #expect(recorder.record(other, source: .typed))
        #expect(store.entries.count == 2)
        #expect(store.entries.first?.sourceLanguage == "pt-BR")
    }

    /// Criterion 39: quitting with a completed translation shown records it (same entry point).
    @Test func quittingRecordsTheShownTranslation() async {
        await pasteAndTranslate("See you tomorrow", "Até amanhã")
        #expect(recorder.recordCurrent())
        #expect(store.entries.map(\.translatedText) == ["Até amanhã"])
    }

    @Test func pastingIntoAnEmptyFieldRecordsNothing() async {
        controller.textChanged("Hello", pasted: true)
        #expect(store.entries.isEmpty)
    }
    // MARK: Origin and source app (phase 1b, criterion 11)

    /// ⌃⌥S in Safari, translate and close → origin `selection`, app "Safari".
    @Test func selectionRecordsOriginAndApp() async {
        recorder.source = RecordSource(origin: .selection, appName: "Safari")
        await pasteAndTranslate("The build keeps failing", "O build continua falhando")
        #expect(recorder.recordCurrent())
        #expect(store.entries.first?.origin == .selection)
        #expect(store.entries.first?.sourceAppName == "Safari")
    }

    /// Unknown or blank app name is stored as no app.
    @Test func blankAppNameIsNil() {
        #expect(RecordSource(origin: .selection, appName: "  ").appName == nil)
        #expect(RecordSource(origin: .selection, appName: nil).appName == nil)
        #expect(RecordSource(origin: .capture, appName: "QuickTime Player").appName == "QuickTime Player")
    }

    /// D5: new text replacing a selection translation records it with the source it had.
    @Test func replacedTranslationKeepsItsOwnSource() async {
        recorder.source = RecordSource(origin: .selection, appName: "Mail")
        await pasteAndTranslate("Text A", "Texto A")
        controller.textChanged("Text B", pasted: true) // the paste hook records A with Mail
        recorder.source = .typed
        #expect(store.entries.first?.origin == .selection)
        #expect(store.entries.first?.sourceAppName == "Mail")

        #expect(await eventually { provider.calls.count == 2 })
        provider.respond(1, with: .success("Texto B"))
        #expect(await eventually { controller.translation == "Texto B" })
        recorder.recordCurrent()
        #expect(store.entries.first?.origin == .typed)
        #expect(store.entries.first?.sourceAppName == nil)
    }
}
