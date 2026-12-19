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

/// Review `p4-a`: the image underline ends at the word, without the token's punctuation.
@Suite("P4 image word boxes without punctuation (2a criterion 32)")
struct OCRWordBoxTests {
    @Test func trailingPunctuationIsCutFromTheBox() {
        let token = "path,"
        let box = CGRect(x: 0.2, y: 0.5, width: 0.1, height: 0.05)
        let narrowed = OCRWordBox.narrowed(box, token: token, wordRange: token.startIndex..<token.index(before: token.endIndex))
        #expect(narrowed.minX == box.minX)
        #expect(narrowed.width < box.width)
        #expect(narrowed.width > box.width * 0.8)
        #expect(narrowed.height == box.height)
    }

    @Test func leadingPunctuationMovesTheStart() {
        let token = "(caveats)"
        let start = token.index(after: token.startIndex)
        let narrowed = OCRWordBox.narrowed(CGRect(x: 0, y: 0, width: 1, height: 1), token: token, wordRange: start..<token.index(before: token.endIndex))
        #expect(narrowed.minX > 0)
        #expect(narrowed.maxX < 1)
    }

    @Test func aWholeTokenKeepsItsBox() {
        let box = CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.1)
        #expect(OCRWordBox.narrowed(box, token: "caveats", wordRange: "caveats".startIndex..<"caveats".endIndex) == box)
    }

    @Test func tokenAroundAWordStopsAtSpaces() {
        let line = "the startup path, but caveats"
        let range = line.range(of: "path")!
        #expect(line[OCRWordBox.token(around: range, in: line)] == "path,")
    }

    @Test(.enabled(if: VisionTextEngine().supportsPair, "Vision OCR unavailable on this machine"))
    func visionWordBoxEndsBeforeTheComma() async throws {
        let image = try #require(TextImage.render("Lazy loading trims the startup path, but caveats apply.", fontSize: 30))
        guard case .text(let result) = await TextRecognizer().recognize(image, pair: capturePair) else {
            Issue.record("expected text")
            return
        }
        let words = result.lines.flatMap(\.words)
        let path = try #require(words.first { $0.text == "path" }?.box)
        let but = try #require(words.first { $0.text == "but" }?.box)
        // In pixels at 30 pt: a space alone left about 4 px with the comma in the box; without it, about 12 px.
        let gap = (but.minX - path.maxX) * CGFloat(image.width)
        print("P4 box gap between \"path\" and \"but\": \(gap) px")
        #expect(gap > 9)
    }
}
