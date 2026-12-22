import AppKit
import Capabilities
import Foundation
import Testing
@testable import Writing

@MainActor
@Suite("WritingDrafts and erase (phase 3c criteria 21, 23, 24)")
struct WritingDraftsTests {
    let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))
    let english = UUID()
    let spanish = UUID()

    private func defaults() -> UserDefaults {
        let name = "WritingDraftsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func draftsArePerStudyLanguageUnderTheDoorKey() {
        let store = defaults()
        let drafts = WritingDrafts(defaults: store)
        drafts.save("Hi Sarah,", for: english)
        #expect(drafts.draft(for: english) == "Hi Sarah,")
        #expect(drafts.draft(for: spanish) == "")
        #expect(store.string(forKey: "writing.draft.\(english.uuidString.lowercased())") == "Hi Sarah,")
        // Reopening the app: a new reader of the same defaults.
        #expect(WritingDrafts(defaults: store).draft(for: english) == "Hi Sarah,")
    }

    @Test func documentSavesItsDraftOnEveryChange() {
        let drafts = WritingDrafts(defaults: defaults())
        let document = WritingDocument(pair: pair, model: FakeWritingModel())
        document.pause = .seconds(3600)
        document.textDidChange = { drafts.save($0, for: english) }
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "Hi")
        #expect(drafts.draft(for: english) == "Hi")
        document.storage.replaceCharacters(in: NSRange(location: 2, length: 0), with: " Sarah")
        #expect(drafts.draft(for: english) == "Hi Sarah")
    }

    @Test func loadedDraftIsNotAnUndoAction() {
        let document = WritingDocument(pair: pair, model: FakeWritingModel())
        document.pause = .seconds(3600)
        document.load("Hi Sarah,")
        #expect(document.text == "Hi Sarah,")
        #expect(!document.undoManager.canUndo)
    }

    @Test func toneStartsFormalAndIsRemembered() {
        let store = defaults()
        let drafts = WritingDrafts(defaults: store)
        #expect(drafts.tone == .formal)
        drafts.tone = .casual
        #expect(WritingDrafts(defaults: store).tone == .casual)
        #expect(store.string(forKey: "writing.tone") == "casual")
    }

    @Test func eraseRemovesEveryDraftAndKeepsTheTone() {
        let store = defaults()
        let drafts = WritingDrafts(defaults: store)
        drafts.save("Hi", for: english)
        drafts.save("Hola", for: spanish)
        drafts.tone = .casual
        store.set("keep", forKey: "other.key")
        drafts.eraseAll()
        #expect(drafts.draft(for: english) == "")
        #expect(drafts.draft(for: spanish) == "")
        #expect(drafts.tone == .casual)
        #expect(store.string(forKey: "other.key") == "keep")
    }

    @Test func eraseEmptiesTheTextUndoAndWorkInFlight() async {
        let model = FakeWritingModel(["I go home.": "I went home."])
        let undo = UndoManager()
        undo.groupsByEvent = false
        let document = WritingDocument(pair: pair, model: model, undoManager: undo)
        document.pause = .seconds(3600)
        document.storage.replaceCharacters(in: NSRange(location: 0, length: 0), with: "I go home.")
        document.correctNow()
        await document.settle()
        document.apply(document.corrections[0].id)
        #expect(document.undoManager.canUndo)

        document.storage.replaceCharacters(in: NSRange(location: document.storage.length, length: 0), with: "\nShe go out.")
        model.hold = true
        document.correctNow()
        document.erase()
        model.release()
        await document.settle()

        #expect(document.text == "")
        #expect(document.corrections.isEmpty)
        #expect(!document.undoManager.canUndo)
        document.undoManager.undo()
        #expect(document.text == "")
    }
}
