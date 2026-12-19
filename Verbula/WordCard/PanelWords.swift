import Foundation
import Lexicon
import Study
import Translate

/// What P1 needs to make its words clickable (criteria 1, 4, 28): the vocabulary, the study language
/// the panel translates with and the targets of its text, read once per text.
@MainActor
final class PanelWords {
    let vocabulary: Vocabulary
    /// `StudyLanguage.id` of the pair the panel translates with, and the origin of its text.
    var context: () -> (studyLanguageID: UUID?, source: RecordSource) = { (nil, .typed) }

    private var cache: (text: String, language: Locale.Language, targets: [WordTarget])?

    init(vocabulary: Vocabulary) {
        self.vocabulary = vocabulary
    }

    /// `WordTarget.all(in:language:)` of the last text asked for, kept until the text changes.
    func targets(in text: String, language: Locale.Language) -> [WordTarget] {
        if let cache, cache.text == text, cache.language == language { return cache.targets }
        let targets = WordTarget.all(in: text, language: language)
        cache = (text, language, targets)
        return targets
    }
}

extension TextSide {
    /// `WordCardController` anchor names of P1's two columns.
    var panelAnchor: String {
        switch self {
        case .source: "p1.source"
        case .target: "p1.target"
        }
    }
}
