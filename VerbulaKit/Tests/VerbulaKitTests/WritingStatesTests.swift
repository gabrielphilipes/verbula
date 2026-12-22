import AppKit
import Capabilities
import Foundation
import Testing
@testable import Writing

@MainActor
@Suite("WritingDocument states (phase 3c criteria 11-20)")
struct WritingStatesTests {
    let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    private func document(_ model: FakeWritingModel, text: String) -> WritingDocument {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let document = WritingDocument(pair: pair, model: model, undoManager: undo)
        document.pause = .seconds(3600)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
        return document
    }

    private func corrected(_ model: FakeWritingModel, _ text: String) async -> WritingDocument {
        let doc = document(model, text: text)
        doc.correctNow()
        await doc.settle()
        return doc
    }

    // MARK: Criterion 11

    @Test func paragraphInTheNativeLanguageIsNotSent() async {
        let model = FakeWritingModel()
        let doc = await corrected(model, "Hi Sarah,\nObrigado pela ajuda com o relatório.\nGabriel")
        #expect(Set(model.requests) == ["Hi Sarah,", "Gabriel"])
        #expect(doc.summary.otherLanguage == 1)
    }

    @Test(arguments: ["Hi Sarah,", "Gabriel", "Thanks in advance,", "I wanted to let you know that the report is late."])
    func studyLanguageParagraphs(_ text: String) {
        #expect(ParagraphLanguage.isStudyLanguage(text, pair: pair))
    }

    @Test(arguments: ["Obrigado pela ajuda com o relatório.", "Eu quero saber quando a reunião começa."])
    func nativeLanguageParagraphs(_ text: String) {
        #expect(!ParagraphLanguage.isStudyLanguage(text, pair: pair))
    }

    @Test func otherLanguageLineGoesWhenTheParagraphIsRewritten() async {
        let model = FakeWritingModel()
        let doc = await corrected(model, "Obrigado pela ajuda com o relatório.")
        #expect(doc.summary.otherLanguage == 1)
        let all = NSRange(location: 0, length: doc.storage.length)
        doc.storage.replaceCharacters(in: all, with: "Thanks for the help with the report.")
        #expect(doc.summary.otherLanguage == 0)
    }

    // MARK: Criterion 12

    @Test func answerInAnotherLanguageGivesNoCorrections() async {
        let model = FakeWritingModel(["I wanted to know when the meeting start.": "Eu queria saber quando a reunião começa."])
        let doc = await corrected(model, "I wanted to know when the meeting start.")
        #expect(doc.corrections.isEmpty)
        #expect(doc.summary.hasCorrected)
        #expect(doc.text == "I wanted to know when the meeting start.")
    }

    // MARK: Criterion 13

    @Test func eachCorrectionGetsItsExplanation() async {
        let model = FakeWritingModel(["I go home until friday.": "I went home by Friday."])
        let doc = await corrected(model, "I go home until friday.")
        #expect(Set(model.explanations) == ["go", "until friday"])
        #expect(doc.corrections.map(\.explanation) == ["Use *went*.", "Use *by Friday*."])
    }

    // MARK: Criterion 14

    @Test func correctingWhileARequestIsInFlightKeepsTheOthers() async {
        let model = FakeWritingModel(["I go home.": "I went home.", "She go out.": "She goes out."])
        let doc = await corrected(model, "I go home.\nShe go out.")
        model.hold = true
        doc.storage.replaceCharacters(in: NSRange(location: 11, length: 3), with: "He")
        doc.correctNow()
        #expect(doc.summary.isCorrecting)
        #expect(doc.corrections.map(\.original) == ["go"])
        model.release()
        await doc.settle()
        #expect(!doc.summary.isCorrecting)
    }

    // MARK: Criteria 15, 20

    @Test func subtitleCountsTheVisibleCorrections() async {
        #expect(SuggestionCount(visible: 0, summary: WritingSummary()) == .hidden)
        let model = FakeWritingModel(["I go home until friday.": "I went home by Friday."])
        let doc = await corrected(model, "I go home until friday.")
        #expect(SuggestionCount(visible: doc.corrections.count, summary: doc.summary) == .some(2))
        doc.ignore(doc.corrections[0].id)
        #expect(SuggestionCount(visible: doc.corrections.count, summary: doc.summary) == .some(1))
        doc.applyAll()
        #expect(SuggestionCount(visible: doc.corrections.count, summary: doc.summary) == .none)
    }

    @Test func correctTextHasNoSuggestions() async {
        let doc = await corrected(FakeWritingModel(), "Hi Sarah,")
        #expect(doc.corrections.isEmpty)
        #expect(SuggestionCount(visible: 0, summary: doc.summary) == .none)
    }

    // MARK: Criteria 16, 16b, 17

    @Test func failedParagraphsAreRetriedAlone() async {
        let model = FakeWritingModel(["I go home.": "I went home."])
        model.fail("She go out.", with: .failed)
        let doc = await corrected(model, "I go home.\nShe go out.")
        #expect(doc.summary.failed == 1)
        #expect(doc.corrections.map(\.original) == ["go"])

        model.answer("She go out.", with: "She goes out.")
        model.fail("She go out.", with: .none)
        doc.retryFailed()
        await doc.settle()
        #expect(model.requests.filter { $0 == "I go home." }.count == 1)
        #expect(model.requests.filter { $0 == "She go out." }.count == 2)
        #expect(doc.summary.failed == 0)
        #expect(doc.corrections.count == 2)
    }

    @Test func rateLimitedIsPendingWithoutAFailureLine() async {
        let model = FakeWritingModel(["I go home.": "I went home."])
        model.fail("I go home.", with: .rateLimited)
        let doc = await corrected(model, "I go home.")
        #expect(doc.summary.failed == 0)
        #expect(!doc.summary.isCorrecting)
        model.fail("I go home.", with: .none)
        doc.retryRateLimited()
        await doc.settle()
        #expect(doc.corrections.map(\.replacement) == ["went"])
    }

    @Test func tooLongParagraphHasItsLine() async {
        let model = FakeWritingModel()
        model.fail("A very long paragraph.", with: .tooLong)
        let doc = await corrected(model, "A very long paragraph.\nHi Sarah,")
        #expect(doc.summary.tooLong == 1)
        #expect(doc.summary.failed == 0)
        doc.retryFailed()
        await doc.settle()
        #expect(model.requests.filter { $0 == "A very long paragraph." }.count == 1, "too long is not retried")
    }

    // MARK: Criterion 18

    @Test func ignoredCorrectionStaysHiddenUntilTheParagraphChanges() async {
        let model = FakeWritingModel(["I go home.": "I went home."])
        let doc = await corrected(model, "I go home.")
        doc.ignore(doc.corrections[0].id)
        #expect(doc.corrections.isEmpty)
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.isEmpty, "not asked again while the paragraph is the same")

        model.answer("I go home!", with: "I went home!")
        doc.storage.replaceCharacters(in: NSRange(location: 9, length: 1), with: "!")
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.map(\.original) == ["go"])
    }

    // MARK: Criterion 19

    @Test func applyAllIsOneUndoAction() async {
        let text = "I didn't received the report.\nCould you send it until friday? I am needing it."
        let model = FakeWritingModel([
            "I didn't received the report.": "I didn't receive the report.",
            "Could you send it until friday? I am needing it.": "Could you send it by Friday? I need it.",
        ])
        let doc = await corrected(model, text)
        #expect(doc.corrections.count == 3)
        doc.applyAll()
        #expect(doc.text == "I didn't receive the report.\nCould you send it by Friday? I need it.")
        #expect(doc.corrections.isEmpty)
        doc.undoManager.undo()
        #expect(doc.text == text)
        #expect(!doc.undoManager.canUndo)
    }

    @Test func applyAllWithoutCorrectionsDoesNothing() async {
        let doc = await corrected(FakeWritingModel(), "Hi Sarah,")
        doc.applyAll()
        #expect(!doc.undoManager.canUndo)
    }
}

@MainActor
@Suite("Review fix pass (phase 3c findings 2, 3)")
struct WritingFixPassTests {
    let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    private func corrected(_ model: FakeWritingModel, _ text: String) async -> WritingDocument {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let doc = WritingDocument(pair: pair, model: model, undoManager: undo)
        doc.pause = .seconds(3600)
        doc.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
        doc.correctNow()
        await doc.settle()
        return doc
    }

    /// Finding 2: "Aplicar" in the second of two identical paragraphs changes the second.
    @Test func identicalParagraphsApplyTheirOwnCorrection() async {
        let model = FakeWritingModel(["I am needing it now.": "I need it now."])
        let doc = await corrected(model, "I am needing it now.\nI am needing it now.")
        #expect(doc.corrections.count == 2)
        #expect(Set(doc.corrections.map(\.id)).count == 2)
        let second = try! #require(doc.corrections.last)
        #expect(second.range.location > 20)
        doc.apply(second.id)
        #expect(doc.text == "I am needing it now.\nI need it now.")
        #expect(doc.corrections.map(\.range.location) == [2])
        doc.applyAll()
        #expect(doc.text == "I need it now.\nI need it now.")
    }

    /// Finding 3: a correction never adds a line break (Q11).
    @Test func correctionNeverAddsALineBreak() async {
        let model = FakeWritingModel(["Yesterday I go too school.": "Yesterday I went\nto school."])
        let doc = await corrected(model, "Yesterday I go too school.")
        #expect(doc.corrections.allSatisfy { $0.replacement.rangeOfCharacter(from: .newlines) == nil })
        doc.applyAll()
        #expect(doc.text == "Yesterday I went to school.")
    }

    @Test func filterDropsAReplacementWithABreak() {
        let change = TextChange(range: NSRange(location: 0, length: 2), original: "go", replacement: "went\nto")
        #expect(CorrectionFilter.valid([change], in: "go too").isEmpty)
    }
}
