import Capabilities
import CoreGraphics
import Foundation
import Testing
@testable import Capture

@Suite("TextRecognizer: languages, outcome and warm-up (criteria 21, 22, 27)")
struct CaptureRecognizerTests {
    let image = TextImage.render("Hello")!

    // MARK: - Languages (criterion 27)

    @Test func requestsThePairsLanguagesStudyFirst() {
        let supported = ["zh-Hans", "pt-BR", "en-US", "fr-FR"].map(Locale.Language.init(identifier:))
        let languages = OCRSupport.recognitionLanguages(for: capturePair, supported: supported)
        #expect(languages.map(\.minimalIdentifier) == ["en", "pt"])
        #expect(languages == [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR")])
    }

    @Test func exactRegionWinsOverTheDefaultRegion() {
        let pair = LanguagePair(native: capturePortuguese, study: Locale.Language(identifier: "en-GB"))
        let supported = ["en-US", "en-GB", "pt-PT", "pt-BR"].map(Locale.Language.init(identifier:))
        let languages = OCRSupport.recognitionLanguages(for: pair, supported: supported)
        #expect(languages == [Locale.Language(identifier: "en-GB"), Locale.Language(identifier: "pt-BR")])
    }

    @Test func languageWithoutRegionPrefersItsDefaultRegion() {
        let pair = LanguagePair(native: Locale.Language(identifier: "pt"), study: captureEnglish)
        let supported = ["pt-PT", "pt-BR", "en-GB", "en-US"].map(Locale.Language.init(identifier:))
        let languages = OCRSupport.recognitionLanguages(for: pair, supported: supported)
        #expect(languages == [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR")])
    }

    @Test func onlyOneSupportedLanguageStillCaptures() {
        let recognizer = TextRecognizer(engine: FakeOCREngine(supported: [Locale.Language(identifier: "pt-BR")], answer: .lines([])))
        #expect(recognizer.recognitionLanguages(for: capturePair) == [Locale.Language(identifier: "pt-BR")])
        #expect(recognizer.supportsCapture(for: capturePair))
    }

    @Test func neitherLanguageSupportedHidesCapture() async {
        let engine = FakeOCREngine(supported: ["zh-Hans", "fr-FR"].map(Locale.Language.init(identifier:)),
                                   answer: .lines([line("x", row: 0)]))
        let recognizer = TextRecognizer(engine: engine)
        #expect(!recognizer.supportsCapture(for: capturePair))
        guard case .noText(nil) = await recognizer.recognize(image, pair: capturePair) else {
            Issue.record("expected no text")
            return
        }
        #expect(engine.calls.isEmpty)
    }

    // MARK: - Outcome (criterion 22)

    @Test func recognizedLinesBecomeText() async {
        let engine = FakeOCREngine(answer: .lines([line("delayed.", row: 1), line("The rollout was", row: 0)]))
        let outcome = await TextRecognizer(engine: engine).recognize(image, pair: capturePair)
        guard case .text(let result) = outcome else {
            Issue.record("expected text, got \(outcome)")
            return
        }
        #expect(result.text == "The rollout was delayed.")
        #expect(engine.calls.first?.languages == [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR")])
    }

    @Test func noLinesIsNoTextWithoutError() async {
        let outcome = await TextRecognizer(engine: FakeOCREngine(answer: .lines([]))).recognize(image, pair: capturePair)
        guard case .noText(nil) = outcome else {
            Issue.record("expected no text without error, got \(outcome)")
            return
        }
    }

    @Test func onlyBlankLinesIsNoText() async {
        let engine = FakeOCREngine(answer: .lines([line("  ", row: 0)]))
        guard case .noText(nil) = await TextRecognizer(engine: engine).recognize(image, pair: capturePair) else {
            Issue.record("expected no text")
            return
        }
    }

    @Test func ocrErrorIsNoTextCarryingTheError() async {
        let outcome = await TextRecognizer(engine: FakeOCREngine(answer: .failure)).recognize(image, pair: capturePair)
        guard case .noText(let error?) = outcome else {
            Issue.record("expected no text with the error, got \(outcome)")
            return
        }
        #expect(error is FakeCaptureError)
    }

    // MARK: - Warm-up (criterion 21)

    @Test func warmUpReturnsWithoutWaitingForTheOCR() async {
        let engine = FakeOCREngine(answer: .wait)
        let recognizer = TextRecognizer(engine: engine)

        let start = ContinuousClock.now
        let task = recognizer.warmUp(pair: capturePair)
        #expect(ContinuousClock.now - start < .milliseconds(50))

        // The request is running (suspended in the engine) while the caller already moved on.
        #expect(await eventuallyNonisolated { engine.pendingCount == 1 })
        engine.finish(with: [line("Verbula", row: 0)])
        await task.value
    }

    @Test func warmUpRunsAtUtilityPriorityWithThePairsLanguages() async {
        let engine = FakeOCREngine(answer: .wait)
        let task = TextRecognizer(engine: engine).warmUp(pair: capturePair)
        // Read the priority before awaiting the task: awaiting it would escalate its priority.
        #expect(await eventuallyNonisolated { engine.pendingCount == 1 })
        let call = engine.calls.first
        #expect(call?.priority == .utility)
        #expect(call?.languages == [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR")])
        engine.finish(with: [])
        await task.value
    }

    @Test func warmUpSkipsWhenTheOCRReadsNeitherLanguage() async {
        let engine = FakeOCREngine(supported: [Locale.Language(identifier: "fr-FR")], answer: .lines([]))
        await TextRecognizer(engine: engine).warmUp(pair: capturePair).value
        #expect(engine.calls.isEmpty)
    }

    @Test func warmUpFailureIsSwallowed() async {
        let engine = FakeOCREngine(answer: .failure)
        await TextRecognizer(engine: engine).warmUp(pair: capturePair).value
        #expect(engine.calls.count == 1)
    }
}

/// Waits (real time, up to ~2 s) until `condition` holds, off the main actor.
func eventuallyNonisolated(_ condition: @Sendable () -> Bool) async -> Bool {
    for _ in 0..<2000 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(1))
    }
    return condition()
}
