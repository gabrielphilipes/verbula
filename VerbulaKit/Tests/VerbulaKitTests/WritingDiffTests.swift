import Foundation
import Testing
@testable import Writing

@Suite("WritingDiff and CorrectionFilter (phase 3c criteria 5, 6)")
struct WritingDiffTests {
    let english = Locale.Language(identifier: "en")

    private func changes(_ original: String, _ corrected: String, language: Locale.Language? = nil) -> [TextChange] {
        CorrectionFilter.valid(
            WritingDiff.changes(from: original, to: corrected, language: language ?? english),
            in: original
        )
    }

    @Test func oneWordChange() {
        let result = changes("I didn't received the report", "I didn't receive the report")
        #expect(result.map(\.original) == ["received"])
        #expect(result.map(\.replacement) == ["receive"])
        #expect(result.first?.range == NSRange(location: 9, length: 8))
    }

    @Test func consecutiveWordsAreOneChange() {
        let result = changes("Could you send it until friday?", "Could you send it by Friday?")
        #expect(result.map(\.original) == ["until friday"])
        #expect(result.map(\.replacement) == ["by Friday"])
    }

    @Test func changesSeparatedByOneEqualWordAreTwo() {
        let result = changes("I go to school and talk with friends", "I went to school and talked with friends")
        #expect(result.map(\.original) == ["go", "talk"])
        #expect(result.map(\.replacement) == ["went", "talked"])
    }

    @Test func spacesAndBreaksAreNeverAChange() {
        #expect(changes("Thanks  in advance,", "Thanks in advance,").isEmpty)
        #expect(changes("Hi  Sarah ,", "Hi Sarah,").isEmpty)
    }

    @Test func identicalParagraphHasNoChange() {
        #expect(changes("Hi Sarah,", "Hi Sarah,").isEmpty)
    }

    @Test func caseChangeIsAChange() {
        let result = changes("send it by friday", "send it by Friday")
        #expect(result.map(\.original) == ["friday"])
        #expect(result.map(\.replacement) == ["Friday"])
    }

    @Test func addedWordGoesWithTheWordBefore() {
        let result = changes("I am 30 years", "I am 30 years old")
        #expect(result.map(\.original) == ["years"])
        #expect(result.map(\.replacement) == ["years old"])
    }

    @Test func removedWordGoesWithTheWordBefore() {
        let result = changes("Can you explain me it", "Can you explain it")
        #expect(result.map(\.original) == ["explain me"])
        #expect(result.map(\.replacement) == ["explain"])
    }

    @Test func addedFirstWordGoesWithTheWordAfter() {
        let result = changes("report is ready", "The report is ready")
        #expect(result.map(\.original) == ["report"])
        #expect(result.map(\.replacement) == ["The report"])
    }

    @Test func japaneseComparesWordsNotTheParagraph() {
        let result = changes("昨日学校に行きます", "昨日学校に行きました", language: Locale.Language(identifier: "ja"))
        #expect(result.count == 1)
        let change = try! #require(result.first)
        #expect(!change.original.contains("昨日"))
        #expect(change.original != "昨日学校に行きます")
    }

    // MARK: CorrectionFilter

    @Test func filterDropsNoOpChange() {
        let text = "I have 30 years"
        let noop = TextChange(range: NSRange(location: 10, length: 5), original: "years", replacement: "years")
        #expect(CorrectionFilter.valid([noop], in: text).isEmpty)
    }

    @Test func filterAcceptsSpanEndingAtTheParagraphEnd() {
        let text = "I have 30 years"
        let change = TextChange(range: NSRange(location: 10, length: 5), original: "years", replacement: "years old")
        #expect(CorrectionFilter.valid([change], in: text) == [change])
    }

    @Test func filterDropsSpanOutsideTheParagraph() {
        let text = "I have 30 years"
        let change = TextChange(range: NSRange(location: 10, length: 6), original: "years", replacement: "year")
        #expect(CorrectionFilter.valid([change], in: text).isEmpty)
    }

    @Test func filterDropsSpanThatIsNotTheOriginal() {
        let text = "I have 30 years"
        let change = TextChange(range: NSRange(location: 0, length: 1), original: "We", replacement: "They")
        #expect(CorrectionFilter.valid([change], in: text).isEmpty)
    }

    @Test func filterDropsOverlappingChange() {
        let text = "Yesterday I go home"
        let first = TextChange(range: NSRange(location: 0, length: 11), original: "Yesterday I", replacement: "Yesterday I went")
        let second = TextChange(range: NSRange(location: 12, length: 2), original: "go", replacement: "went")
        let overlapping = TextChange(range: NSRange(location: 10, length: 4), original: "I go", replacement: "I went")
        #expect(CorrectionFilter.valid([first, overlapping, second], in: text) == [first, second])
    }

    // MARK: Paragraphs

    @Test func paragraphsAreLines() {
        let paragraphs = Paragraphs.split("Hi Sarah,\n\nThanks,\nGabriel")
        #expect(paragraphs.map(\.text) == ["Hi Sarah,", "", "Thanks,", "Gabriel"])
        #expect(paragraphs[2].range == NSRange(location: 11, length: 7))
        #expect(paragraphs[1].isBlank)
        #expect(Paragraph(range: NSRange(location: 0, length: 3), text: " \t ").isBlank)
    }
}
