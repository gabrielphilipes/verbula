import Capabilities
import Foundation
import Observation
import Writing

/// The J3 texts, one `WritingDocument` per study language (Must never: "Perder o que escrevi").
/// Owned by `MainWindowController`, not by the view, so a section change or the window closing
/// keeps the text, the corrections and the undo (criterion 22). Each text is saved as the draft
/// of its language on every change (criterion 21).
@MainActor @Observable
final class WritingDocuments {
    @ObservationIgnored private let model: WritingModel
    @ObservationIgnored private let drafts: WritingDrafts
    @ObservationIgnored private var documents: [UUID: WritingDocument] = [:]
    @ObservationIgnored private var activeID: UUID?

    /// Criterion 24: the tone of "Mais natural", remembered in `writing.tone`.
    var tone: WritingTone {
        didSet { drafts.tone = tone }
    }

    init(model: WritingModel = OnDeviceWritingModel(), drafts: WritingDrafts = WritingDrafts()) {
        self.model = model
        self.drafts = drafts
        self.tone = drafts.tone
    }

    /// Criterion 7b: another study language became active; the previous one's requests stop.
    func activate(studyLanguageID: UUID?) {
        guard activeID != studyLanguageID else { return }
        if let activeID { documents[activeID]?.suspend() }
        activeID = studyLanguageID
        if let studyLanguageID { documents[studyLanguageID]?.resume() }
    }

    /// The active study language's document, once the J3 opened it.
    var activeDocument: WritingDocument? {
        activeID.flatMap { documents[$0] }
    }

    /// The document of a study language, opened on its draft (criterion 21).
    func document(studyLanguageID: UUID, pair: LanguagePair) -> WritingDocument {
        if let document = documents[studyLanguageID], document.pair == pair { return document }
        let document = WritingDocument(pair: pair, model: model)
        document.load(drafts.draft(for: studyLanguageID))
        let drafts = drafts
        document.textDidChange = { text in drafts.save(text, for: studyLanguageID) }
        documents[studyLanguageID] = document
        return document
    }

    /// Criterion 23: "Apagar todos os dados" empties every text and undo stack and removes the drafts.
    func eraseAll() {
        documents.values.forEach { $0.erase() }
        drafts.eraseAll()
    }

    /// Criterion 1 (F7.5, Q12-1): whether the J3 exists for the pair.
    static func isAvailable(for pair: LanguagePair) -> Bool {
        WritingAvailability.system(pair)
    }
}
