import CoreGraphics
import Testing
@testable import Capture

@Suite("OCR text assembly: reading order and joining lines (S3, criterion 17)")
struct CaptureTextAssemblyTests {
    @Test func linesOfOneParagraphJoinWithASpace() {
        let result = OCRResult(lines: [
            line("The rollout was delayed", row: 0),
            line("because of a bug.", row: 1),
        ])
        #expect(result.text == "The rollout was delayed because of a bug.")
    }

    @Test func linesComeTopToBottomWhateverVisionsOrder() {
        let result = OCRResult(lines: [
            line("third", row: 2),
            line("first", row: 0),
            line("second", row: 1),
        ])
        #expect(result.lines.map(\.text) == ["first", "second", "third"])
        #expect(result.text == "first second third")
    }

    @Test func sameRowReadsLeftToRight() {
        let result = OCRResult(lines: [
            line("right", row: 0, x: 0.6, width: 0.3),
            line("left", row: 0, x: 0.05, width: 0.3),
            line("below", row: 1),
        ])
        #expect(result.lines.map(\.text) == ["left", "right", "below"])
        #expect(result.text == "left right below")
    }

    @Test func sideBySideColumnsAreReadOneAfterTheOther() {
        // The review probe: two columns with their rows at the same heights.
        let result = OCRResult(lines: [
            line("The rollout was", row: 0, x: 0.05, width: 0.4),
            line("Prices rose in", row: 0, x: 0.55, width: 0.4),
            line("delayed by a week.", row: 1, x: 0.05, width: 0.4),
            line("every region.", row: 1, x: 0.55, width: 0.4),
        ])
        #expect(result.lines.map(\.text) == ["The rollout was", "delayed by a week.", "Prices rose in", "every region."])
        #expect(result.text == "The rollout was delayed by a week.\nPrices rose in every region.")
    }

    @Test func oneLineSplitInPiecesStillReadsLeftToRight() {
        // Pieces on one baseline with gaps between them are not columns.
        let result = OCRResult(lines: [
            line("was delayed", row: 0, x: 0.4, width: 0.25),
            line("The rollout", row: 0, x: 0.05, width: 0.3),
            line("by a week.", row: 0, x: 0.7, width: 0.25),
        ])
        #expect(result.text == "The rollout was delayed by a week.")
    }

    @Test func aShortLastLineDoesNotMakeAColumn() {
        // The gap after "The rollout" is empty on both rows, but the right piece holds one row only.
        let result = OCRResult(lines: [
            line("The rollout", row: 0, x: 0.05, width: 0.3),
            line("was delayed", row: 0, x: 0.4, width: 0.4),
            line("again.", row: 1, x: 0.05, width: 0.1),
        ])
        #expect(result.text == "The rollout was delayed again.")
    }

    @Test func slightlyTiltedLinesStillShareARow() {
        // A box a third of a line lower still overlaps more than half: same row.
        let left = OCRLine(text: "left", box: CGRect(x: 0.05, y: 0.50, width: 0.3, height: 0.06))
        let right = OCRLine(text: "right", box: CGRect(x: 0.6, y: 0.48, width: 0.3, height: 0.06))
        #expect(OCRResult(lines: [right, left]).lines.map(\.text) == ["left", "right"])
    }

    @Test func aWideGapStartsANewParagraph() {
        let result = OCRResult(lines: [
            line("First paragraph ends here.", row: 0),
            line("Second paragraph", row: 2), // one empty row between them
            line("continues.", row: 3),
        ])
        #expect(result.text == "First paragraph ends here.\nSecond paragraph continues.")
    }

    @Test func gapJustUnderTheThresholdStaysInTheParagraph() {
        // Height 0.1; a gap of 0.07 (< 0.75 × 0.1) joins, a gap of 0.08 (> 0.075) breaks.
        let top = OCRLine(text: "one", box: CGRect(x: 0, y: 0.8, width: 0.5, height: 0.1))
        let near = OCRLine(text: "two", box: CGRect(x: 0, y: 0.63, width: 0.5, height: 0.1))
        let far = OCRLine(text: "two", box: CGRect(x: 0, y: 0.62, width: 0.5, height: 0.1))
        #expect(OCRResult(lines: [top, near]).text == "one two")
        #expect(OCRResult(lines: [top, far]).text == "one\ntwo")
    }

    @Test func hyphenAtTheEndOfALineJoinsWithoutASpace() {
        let result = OCRResult(lines: [
            line("a well-", row: 0),
            line("known bug", row: 1),
        ])
        #expect(result.text == "a well-known bug")
    }

    @Test func dashAfterASpaceIsNotAHyphen() {
        let result = OCRResult(lines: [
            line("it failed -", row: 0),
            line("again", row: 1),
        ])
        #expect(result.text == "it failed - again")
    }

    @Test func japaneseLinesJoinWithoutASpace() {
        let result = OCRResult(lines: [
            line("本格的に", row: 0),
            line("始まった。", row: 1),
        ])
        #expect(result.text == "本格的に始まった。")
    }

    @Test func japaneseNextToLatinKeepsTheSpace() {
        let result = OCRResult(lines: [
            line("deploy", row: 0),
            line("が遅れた", row: 1),
        ])
        #expect(result.text == "deploy が遅れた")
    }

    @Test func blankLinesAreDroppedAndLinesTrimmed() {
        let result = OCRResult(lines: [
            line("  Hello  ", row: 0),
            line("   ", row: 1),
            line("world ", row: 2),
        ])
        #expect(result.lines.map(\.text) == ["  Hello  ", "world "])
        // The blank row leaves a gap, so "world" starts a new paragraph.
        #expect(result.text == "Hello\nworld")
    }

    @Test func noLinesIsEmptyText() {
        #expect(OCRResult(lines: []).text == "")
        #expect(OCRResult(lines: [line(" ", row: 0)]).text == "")
    }

    @Test func wordBoxesSurviveReordering() {
        let words = [OCRWord(text: "Hi", box: CGRect(x: 0.1, y: 0.9, width: 0.1, height: 0.05))]
        let top = OCRLine(text: "Hi", box: CGRect(x: 0.05, y: 0.9, width: 0.5, height: 0.05), words: words)
        let result = OCRResult(lines: [line("below", row: 3), top])
        #expect(result.lines.first?.words == words)
    }
}
