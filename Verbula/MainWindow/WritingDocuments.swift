import Capabilities
import Foundation
import Writing

/// The J3 texts, one `WritingDocument` per study language (Must never: "Perder o que escrevi").
/// Owned by `MainWindowController`, not by the view, so a section change or the window closing
/// keeps the text, the corrections and the undo (criterion 22).
@MainActor
final class WritingDocuments {
    private let model: WritingModel
    private var documents: [UUID: WritingDocument] = [:]
    private var activeID: UUID?

    init(model: WritingModel = OnDeviceWritingModel()) {
        self.model = model
    }

    /// Criterion 7b: another study language became active; the previous one's requests stop.
    func activate(studyLanguageID: UUID?) {
        guard activeID != studyLanguageID else { return }
        if let activeID { documents[activeID]?.suspend() }
        activeID = studyLanguageID
        if let studyLanguageID { documents[studyLanguageID]?.resume() }
    }

    /// The document of a study language.
    func document(studyLanguageID: UUID, pair: LanguagePair) -> WritingDocument {
        if let document = documents[studyLanguageID], document.pair == pair { return document }
        let document = WritingDocument(pair: pair, model: model)
        documents[studyLanguageID] = document
        return document
    }

    /// Criterion 1 (F7.5, Q12-1): whether the J3 exists for the pair.
    static func isAvailable(for pair: LanguagePair) -> Bool {
        WritingAvailability.system(pair)
    }
}
