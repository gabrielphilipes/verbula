import Capabilities
import CoreGraphics
import Foundation
import Testing
@testable import Capture

@MainActor
@Suite("P4 recognition state: skeleton after 300 ms, no text (criteria 20, 22)")
struct CaptureRecognitionStateTests {
    let image = TextImage.render("Hello")!
    let clock = TestClock()

    func model(_ engine: FakeOCREngine) -> CaptureRecognition {
        CaptureRecognition(recognizer: TextRecognizer(engine: engine), pair: capturePair, clock: clock)
    }

    @Test func showsOnlyTheImageBeforeThreeHundredMilliseconds() async {
        let engine = FakeOCREngine(answer: .wait)
        let model = model(engine)

        let run = Task { await model.recognize(image) }
        #expect(await eventually { engine.pendingCount == 1 && clock.sleeperCount == 1 })
        #expect(model.phase == .recognizing(showsSkeleton: false))
        #expect(model.image != nil)

        clock.advance(by: .milliseconds(299))
        await settle()
        #expect(model.phase == .recognizing(showsSkeleton: false))

        clock.advance(by: .milliseconds(1))
        #expect(await eventually { model.phase == .recognizing(showsSkeleton: true) })

        engine.finish(with: [line("The rollout was delayed.", row: 0)])
        await run.value
        #expect(model.phase == .text(OCRResult(lines: [line("The rollout was delayed.", row: 0)])))
    }

    @Test func fastResultNeverShowsTheSkeleton() async {
        let engine = FakeOCREngine(answer: .wait)
        let model = model(engine)

        let run = Task { await model.recognize(image) }
        #expect(await eventually { engine.pendingCount == 1 })
        clock.advance(by: .milliseconds(200))
        engine.finish(with: [line("Hi", row: 0)])
        await run.value
        clock.advance(by: .milliseconds(200))
        await settle()

        #expect(model.phase == .text(OCRResult(lines: [line("Hi", row: 0)])))
        #expect(clock.sleeperCount == 0)
    }

    @Test func emptyOrFailedOCRShowsNoText() async {
        let empty = model(FakeOCREngine(answer: .lines([])))
        await empty.recognize(image)
        #expect(empty.phase == .noText)
        #expect(empty.image != nil) // the P4 keeps showing the capture

        let failed = model(FakeOCREngine(answer: .failure))
        await failed.recognize(image)
        #expect(failed.phase == .noText)
    }

    @Test func resetDropsTheImageAndALateResult() async {
        let engine = FakeOCREngine(answer: .wait)
        let model = model(engine)

        let run = Task { await model.recognize(image) }
        #expect(await eventually { engine.pendingCount == 1 })
        model.reset()
        #expect(model.phase == .idle)
        #expect(model.image == nil)

        engine.finish(with: [line("late", row: 0)])
        await run.value
        clock.advance(by: .milliseconds(300))
        await settle()
        #expect(model.phase == .idle)
    }

    @Test func failedCaptureShowsNoTextWithoutAnImageAndDropsALateResult() async {
        let engine = FakeOCREngine(answer: .wait)
        let model = model(engine)

        let run = Task { await model.recognize(image) }
        #expect(await eventually { engine.pendingCount == 1 })
        model.showNoText()
        #expect(model.phase == .noText)
        #expect(model.image == nil)

        engine.finish(with: [line("late", row: 0)])
        await run.value
        clock.advance(by: .milliseconds(300))
        await settle()
        #expect(model.phase == .noText)
    }

    @Test func captureAgainReplacesTheOldResult() async {
        let first = FakeOCREngine(answer: .lines([]))
        let model = model(first)
        await model.recognize(image)
        #expect(model.phase == .noText)

        // "Capturar de novo": the same model recognizes the new capture.
        let second = TextImage.render("Again")!
        model.reset()
        await model.recognize(second)
        #expect(model.phase == .noText)
        #expect(model.image === second)
    }

    // 1c criterion 35: the OCR recognizes with the pair active when the capture is recognized.
    @Test func recognizesWithThePairActiveAtRecognitionTime() async {
        let spanish = Locale.Language(identifier: "es-ES")
        let engine = FakeOCREngine(
            supported: [Locale.Language(identifier: "en-US"), Locale.Language(identifier: "pt-BR"), spanish],
            answer: .lines([])
        )
        var active = capturePair
        let model = CaptureRecognition(recognizer: TextRecognizer(engine: engine), pair: { active }, clock: clock)

        await model.recognize(image)
        active = LanguagePair(native: capturePortuguese, study: Locale.Language(identifier: "es"))
        await model.recognize(image)

        #expect(engine.calls.count == 2)
        #expect(engine.calls[0].languages.map(\.minimalIdentifier).contains("en"))
        #expect(!engine.calls[1].languages.map(\.minimalIdentifier).contains("en"))
        #expect(engine.calls[1].languages.contains(spanish))
    }
}
