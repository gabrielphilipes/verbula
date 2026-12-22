import AppKit
import Capabilities
import Foundation
import Testing
@testable import Writing

/// A model that answers from a table and records what it was asked. `hold` keeps answers until
/// `release()`, so a test can edit while a request is in flight.
final class FakeWritingModel: WritingModel, @unchecked Sendable {
    private let lock = NSLock()
    private var answers: [String: String]
    private var failures: [String: WritingFailure] = [:]
    private var asked: [String] = []
    private var waiting: [CheckedContinuation<Void, Never>] = []
    private var explained: [String] = []
    private var rewrites: [String: String] = [:]
    private var rewritten: [String] = []
    var hold = false

    init(_ answers: [String: String] = [:]) {
        self.answers = answers
    }

    var requests: [String] { lock.withLock { asked } }
    var explanations: [String] { lock.withLock { explained } }
    var rewriteRequests: [String] { lock.withLock { rewritten } }

    /// `nil` makes the rewrite of `paragraph` fail.
    func rewrite(_ paragraph: String, as text: String?) {
        lock.withLock { rewrites[paragraph] = text ?? "\u{0}" }
    }

    func answer(_ paragraph: String, with corrected: String) {
        lock.withLock { answers[paragraph] = corrected }
    }

    func fail(_ paragraph: String, with failure: WritingFailure?) {
        lock.withLock { failures[paragraph] = failure }
    }

    func release() {
        let continuations = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            hold = false
            defer { waiting = [] }
            return waiting
        }
        continuations.forEach { $0.resume() }
    }

    func correct(_ paragraph: String, pair: LanguagePair) async throws -> String {
        lock.withLock { asked.append(paragraph) }
        if lock.withLock({ hold }) {
            await withCheckedContinuation { continuation in
                lock.withLock { waiting.append(continuation) }
            }
        }
        try Task.checkCancellation()
        if let failure = lock.withLock({ failures[paragraph] }) { throw failure }
        return lock.withLock { answers[paragraph] } ?? paragraph
    }

    func rewrite(_ paragraph: String, tone: WritingTone, pair: LanguagePair) async throws -> String {
        lock.withLock { rewritten.append("\(tone.rawValue):\(paragraph)") }
        if lock.withLock({ hold }) {
            await withCheckedContinuation { continuation in
                lock.withLock { waiting.append(continuation) }
            }
        }
        try Task.checkCancellation()
        let answer = lock.withLock { rewrites[paragraph] } ?? paragraph
        if answer == "\u{0}" { throw WritingFailure.failed }
        return answer
    }

    func explain(_ change: TextChange, in paragraph: String, pair: LanguagePair) async throws -> String {
        lock.withLock { explained.append(change.original) }
        return "Use *\(change.replacement)*."
    }
}

@MainActor
@Suite("WritingDocument (phase 3c criteria 4, 7, 7b, 8, 10)")
struct WritingDocumentTests {
    let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    private func document(_ model: FakeWritingModel, text: String = "") -> WritingDocument {
        let undo = UndoManager()
        undo.groupsByEvent = false
        let document = WritingDocument(pair: pair, model: model, undoManager: undo)
        document.pause = .seconds(3600)
        if !text.isEmpty { type(text, in: document) }
        return document
    }

    /// Typing: a change of the storage, as the editor makes it (no undo group of its own here).
    private func type(_ text: String, in document: WritingDocument, at location: Int? = nil) {
        let at = location ?? document.storage.length
        document.storage.replaceCharacters(in: NSRange(location: at, length: 0), with: text)
    }

    private func replace(_ old: String, with new: String, in document: WritingDocument) {
        let range = (document.storage.string as NSString).range(of: old)
        document.storage.replaceCharacters(in: range, with: new)
    }

    // MARK: Criterion 4

    @Test func onlyChangedNonBlankParagraphsAreSent() async {
        let model = FakeWritingModel()
        let doc = document(model, text: "Hi Sarah,\n\nI go home.\n   \nThanks")
        #expect(model.requests.isEmpty, "nothing is sent before the pause")
        doc.correctNow()
        await doc.settle()
        #expect(Set(model.requests) == ["Hi Sarah,", "I go home.", "Thanks"])

        replace("I go home.", with: "I went home.", in: doc)
        doc.correctNow()
        await doc.settle()
        #expect(model.requests.count == 4)
        #expect(model.requests.last == "I went home.")
    }

    @Test func typingAgainBeforeThePauseSendsNothing() async throws {
        let model = FakeWritingModel()
        let doc = document(model)
        doc.pause = .milliseconds(200)
        type("I go", in: doc)
        try await Task.sleep(for: .milliseconds(100))
        type(" home", in: doc)
        try await Task.sleep(for: .milliseconds(100))
        #expect(model.requests.isEmpty)
        try await Task.sleep(for: .milliseconds(250))
        await doc.settle()
        #expect(model.requests == ["I go home"])
    }

    // MARK: Criteria 8, 9

    @Test func correctionsNeverChangeTheText() async {
        let model = FakeWritingModel(["I didn't received the report.": "I didn't receive the report."])
        let doc = document(model, text: "I didn't received the report.")
        doc.correctNow()
        await doc.settle()
        #expect(doc.text == "I didn't received the report.")
        #expect(doc.storage.string == "I didn't received the report.")
        #expect(doc.corrections.map(\.original) == ["received"])
    }

    @Test func correctionsAreInTextOrderWithAbsoluteRanges() async {
        let model = FakeWritingModel([
            "Hi sarah,": "Hi Sarah,",
            "I go home until friday.": "I went home by Friday.",
        ])
        let doc = document(model, text: "Hi sarah,\nI go home until friday.")
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.map(\.original) == ["sarah", "go", "until friday"])
        let text = doc.text as NSString
        for correction in doc.corrections {
            #expect(text.substring(with: correction.range) == correction.original)
        }
    }

    // MARK: Criterion 7

    @Test func answerForAnEditedParagraphIsDropped() async {
        let model = FakeWritingModel(["I go home": "I went home"])
        model.hold = true
        let doc = document(model, text: "I go home")
        doc.correctNow()
        #expect(doc.summary.isCorrecting)
        type(" now", in: doc)
        model.release()
        await doc.settle()
        #expect(doc.corrections.isEmpty)
        #expect(doc.text == "I go home now")
    }

    @Test func editingAParagraphRemovesItsCorrectionsAtOnce() async {
        let model = FakeWritingModel(["I go home.": "I went home.", "She go out.": "She goes out."])
        let doc = document(model, text: "I go home.\nShe go out.")
        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.count == 2)
        type("!", in: doc, at: 9)
        #expect(doc.corrections.map(\.original) == ["go"])
        #expect(doc.corrections.first.map { (doc.text as NSString).substring(with: $0.range) } == "go")
        #expect(doc.corrections.first?.replacement == "goes")
    }

    // MARK: Criterion 7b

    @Test func suspendCancelsAndDropsWhatArrives() async {
        let model = FakeWritingModel(["I go home": "I went home"])
        model.hold = true
        let doc = document(model, text: "I go home")
        doc.correctNow()
        doc.suspend()
        #expect(!doc.summary.isCorrecting)
        model.release()
        await doc.settle()
        #expect(doc.corrections.isEmpty)
        #expect(doc.text == "I go home")

        doc.correctNow()
        await doc.settle()
        #expect(doc.corrections.map(\.replacement) == ["went"])
    }

    // MARK: Criterion 10

    @Test func applyReplacesKeepsTheOthersAndUndoes() async {
        let paragraph = "I didn't received the report. Could you send it until friday?"
        let model = FakeWritingModel([paragraph: "I didn't receive the report. Could you send it by Friday?"])
        let doc = document(model, text: paragraph)
        doc.correctNow()
        await doc.settle()
        let first = try! #require(doc.corrections.first { $0.original == "received" })

        doc.apply(first.id)
        #expect(doc.text == "I didn't receive the report. Could you send it until friday?")
        #expect(doc.corrections.map(\.original) == ["until friday"])
        let remaining = try! #require(doc.corrections.first)
        #expect((doc.text as NSString).substring(with: remaining.range) == "until friday")
        #expect(model.requests.count == 1, "applying is not a new request")

        doc.undoManager.undo()
        #expect(doc.text == paragraph)
    }

    @Test func applyInASecondParagraphKeepsTheFirst() async {
        let model = FakeWritingModel(["Hi sarah,": "Hi Sarah,", "I go home.": "I went home."])
        let doc = document(model, text: "Hi sarah,\nI go home.")
        doc.correctNow()
        await doc.settle()
        let go = try! #require(doc.corrections.first { $0.original == "go" })
        doc.apply(go.id)
        #expect(doc.text == "Hi sarah,\nI went home.")
        #expect(doc.corrections.map(\.original) == ["sarah"])
    }

    // MARK: Criterion 1

    @Test func availabilityNeedsTheModelAndBothLanguages() {
        let english = Locale.Language(identifier: "en")
        #expect(WritingAvailability.isAvailable(pair, modelOnThisMac: true) { _ in true })
        #expect(!WritingAvailability.isAvailable(pair, modelOnThisMac: false) { _ in true })
        #expect(!WritingAvailability.isAvailable(pair, modelOnThisMac: true) { $0 != english })
        #expect(!WritingAvailability.isAvailable(pair, modelOnThisMac: true) { $0 == english })
    }
}
