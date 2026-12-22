import AppKit
import Capabilities
import Foundation
import Testing
@testable import Writing

@MainActor
@Suite("Mais natural (phase 3c criteria 7b, 25-28)")
struct WritingRewriteTests {
    let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    let text = "Hi Sarah,\n\nI didn't received the report.\nThanks,\nGabriel"

    private func document(_ model: FakeWritingModel) -> WritingDocument {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let document = WritingDocument(pair: pair, model: model, undoManager: undo)
        document.pause = .seconds(3600)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: text)
        return document
    }

    @Test func eachNonBlankParagraphIsRewrittenInTheTone() async {
        let model = FakeWritingModel()
        let doc = document(model)
        doc.rewrite(tone: .casual)
        #expect(doc.isRewriting)
        await doc.settle()
        #expect(Set(model.rewriteRequests) == [
            "casual:Hi Sarah,", "casual:I didn't received the report.", "casual:Thanks,", "casual:Gabriel",
        ])
        #expect(!doc.isRewriting)
    }

    @Test func rewrittenTextKeepsTheBreaksAndIsOneUndo() async {
        let model = FakeWritingModel()
        model.rewrite("Hi Sarah,", as: "Dear Sarah,")
        model.rewrite("I didn't received the report.", as: "I have not received the report yet.\n")
        model.rewrite("Thanks,", as: "Kind regards,")
        let doc = document(model)
        doc.rewrite(tone: .formal)
        await doc.settle()
        #expect(doc.text == "Dear Sarah,\n\nI have not received the report yet.\nKind regards,\nGabriel")
        doc.undoManager.undo()
        #expect(doc.text == text)
    }

    @Test func correctionsRunAgainOnTheNewText() async {
        let model = FakeWritingModel()
        model.rewrite("I didn't received the report.", as: "I still didn't received the report.")
        let doc = document(model)
        doc.rewrite(tone: .formal)
        await doc.settle()
        #expect(model.requests.contains("I still didn't received the report."))
    }

    @Test func failureKeepsTheTextAndShowsTheLine() async {
        let model = FakeWritingModel()
        model.rewrite("Hi Sarah,", as: "Dear Sarah,")
        model.rewrite("Thanks,", as: nil)
        let doc = document(model)
        doc.rewrite(tone: .formal)
        await doc.settle()
        #expect(doc.text == text)
        #expect(doc.rewriteFailed)
        #expect(!doc.undoManager.canUndo)

        model.rewrite("Thanks,", as: "Thank you,")
        doc.rewrite(tone: .formal)
        #expect(!doc.rewriteFailed)
        await doc.settle()
        #expect(doc.text.hasPrefix("Dear Sarah,"))
    }

    /// `j3-natural-falha` (settled mid-build): after a failure no correction shows until the text
    /// changes or "Mais natural" is asked again.
    @Test func failureHidesTheCorrectionsUntilAnEdit() async {
        let model = FakeWritingModel(["I didn't received the report.": "I didn't receive the report."])
        model.rewrite("Thanks,", as: nil)
        let doc = document(model)
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.count == 1)
        doc.rewrite(tone: .formal)
        await doc.settle()
        #expect(doc.rewriteFailed)
        #expect(doc.corrections.isEmpty)
        doc.storage.replaceCharacters(in: NSRange(location: doc.storage.length, length: 0), with: "!")
        #expect(!doc.rewriteFailed)
        #expect(doc.corrections.count == 1)
    }

    @Test func answerInAnotherLanguageIsAFailure() async {
        let model = FakeWritingModel()
        model.rewrite("I didn't received the report.", as: "Eu ainda não recebi o relatório completo.")
        let doc = document(model)
        doc.rewrite(tone: .formal)
        await doc.settle()
        #expect(doc.text == text)
        #expect(doc.rewriteFailed)
    }

    @Test func correctionsWaitWhileRewriting() async {
        let model = FakeWritingModel(["I didn't received the report.": "I didn't receive the report."])
        let doc = document(model)
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.count == 1)
        model.hold = true
        doc.rewrite(tone: .formal)
        doc.apply(doc.corrections[0].id)
        doc.applyAll()
        doc.ignore(doc.corrections[0].id)
        #expect(doc.text == text)
        #expect(doc.corrections.count == 1)
        model.release()
        await doc.settle()
    }

    /// Criterion 7b: "Mais natural" in English, then Spanish becomes active before it ends.
    @Test func anotherLanguageDropsTheRewrite() async {
        let drafts = WritingDrafts(defaults: UserDefaults(suiteName: "WritingRewriteTests.\(UUID())")!)
        let english = UUID()
        let model = FakeWritingModel()
        model.rewrite("Hi Sarah,", as: "Dear Sarah,")
        let doc = document(model)
        drafts.save(doc.text, for: english)
        doc.textDidChange = { drafts.save($0, for: english) }
        model.hold = true
        doc.rewrite(tone: .formal)
        doc.suspend()
        model.release()
        await doc.settle()
        #expect(doc.text == text)
        #expect(drafts.draft(for: english) == text)
        #expect(!doc.isRewriting)
        #expect(!doc.rewriteFailed)
    }

    @Test func editAfterTheRequestDropsTheRewrite() async {
        let model = FakeWritingModel()
        model.rewrite("Hi Sarah,", as: "Dear Sarah,")
        let doc = document(model)
        model.hold = true
        doc.rewrite(tone: .formal)
        doc.storage.replaceCharacters(in: NSRange(location: 0, length: 2), with: "Hello")
        model.release()
        await doc.settle()
        #expect(doc.text.hasPrefix("Hello Sarah,"))
    }
}
