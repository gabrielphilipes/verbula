import Foundation
import Testing
@testable import Capture

/// Real Vision OCR on an image rendered in memory (never a screen capture). Skipped when Vision lists
/// no recognition language for the pair.
@Suite(
    "Vision OCR on a rendered image (criteria 17, 21)",
    .enabled(if: VisionTextEngine().supportsPair, "Vision OCR unavailable on this machine")
)
struct CaptureVisionIntegrationTests {
    @Test func recognizesRenderedEnglishTextWithWordBoxes() async throws {
        let text = "The rollout was delayed because of a bug in the deploy pipeline."
        let image = try #require(TextImage.render(text, fontSize: 30, width: 700))
        let recognizer = TextRecognizer()

        let start = ContinuousClock.now
        let outcome = await recognizer.recognize(image, pair: capturePair)
        let elapsed = ContinuousClock.now - start
        print("OCR (en, \(image.width)x\(image.height) px): \(elapsed.formatted(.units(allowed: [.milliseconds])))")

        guard case .text(let result) = outcome else {
            Issue.record("expected text, got \(outcome)")
            return
        }
        #expect(result.lines.count >= 2) // wrapped at 700 px
        #expect(result.text == text)
        let words = result.lines.flatMap(\.words)
        #expect(words.map(\.text).contains("rollout"))
        #expect(words.allSatisfy { $0.box != nil })
    }

    @Test func recognizesPortuguese() async throws {
        let image = try #require(TextImage.render("O lançamento atrasou por causa de um erro.", fontSize: 30))
        guard case .text(let result) = await TextRecognizer().recognize(image, pair: capturePair) else {
            Issue.record("expected text")
            return
        }
        #expect(result.text == "O lançamento atrasou por causa de um erro.")
    }

    @Test func blankImageIsNoText() async throws {
        let image = try #require(TextImage.render(" ", fontSize: 30, width: 200))
        guard case .noText = await TextRecognizer().recognize(image, pair: capturePair) else {
            Issue.record("expected no text")
            return
        }
    }

    @Test func warmUpRunsTheRealEngine() async {
        let start = ContinuousClock.now
        await TextRecognizer().warmUp(pair: capturePair).value
        print("OCR warm-up: \((ContinuousClock.now - start).formatted(.units(allowed: [.milliseconds])))")
    }
}

extension VisionTextEngine {
    var supportsPair: Bool {
        !OCRSupport.recognitionLanguages(for: capturePair, supported: supportedLanguages()).isEmpty
    }
}
