import Capabilities
import CoreGraphics
import Foundation
import Translate

/// What a click on a word hands to the card (Shape 1): the word, its sentence, the pair and study
/// language the text was translated with, and where the text came from. Built by P1 (S1), P4 and
/// the J4 detail (S5) from a `WordTarget` of their text.
public struct WordLookup: Sendable, Hashable {
    public private(set) var target: WordTarget
    /// The sentence that contains the word, without the spaces around it (`Occurrence.sentence`).
    public let sentence: String
    /// `[start, length]` of each part of the word inside `sentence` (`Occurrence.formRange`).
    public private(set) var formRange: [Int]
    /// The pair the text was translated with; the card translates study → native.
    public let pair: LanguagePair
    /// `StudyLanguage.id` of that pair: "Salvar" writes there, never in "the active one now"
    /// (Must never "Palavra no idioma errado", criterion 27).
    public let studyLanguageID: UUID
    /// Origin and app of the text (`Occurrence.origin`, `sourceAppName`).
    public let source: RecordSource
    /// The date the context is saved with: the click (P1, P4) or the record's date (J4, Q16).
    public let date: Date
    /// The capture shown in P4, in memory only; `nil` for P1 and J4. "Salvar" stores it reduced
    /// (door 3, criteria 33, 34); nothing else writes it anywhere (Must never "Imagem fora do lugar").
    public let image: CGImage?

    /// `nil` when the sentence of `target` is outside `text` (the text changed since it was read).
    public init?(
        target: WordTarget,
        in text: String,
        pair: LanguagePair,
        studyLanguageID: UUID,
        source: RecordSource,
        date: Date,
        image: CGImage? = nil
    ) {
        let utf16 = text as NSString
        guard NSMaxRange(target.sentenceRange) <= utf16.length else { return nil }
        let raw = utf16.substring(with: target.sentenceRange)
        let leading = raw.prefix { $0.isWhitespace || $0.isNewline }
        let sentence = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let offset = target.sentenceRange.location + (String(leading) as NSString).length
        self.target = target
        self.sentence = sentence
        self.formRange = target.ranges.flatMap { [$0.location - offset, $0.length] }
        self.pair = pair
        self.studyLanguageID = studyLanguageID
        self.source = source
        self.date = date
        self.image = image
    }

    /// The same lookup for `part`, a word of the same sentence: the verb of a phrasal for "Ver só"
    /// (criterion 30). Everything else (sentence, pair, study language, origin, date) is kept.
    public func narrowed(to part: WordTarget) -> WordLookup {
        guard let first = target.ranges.first, let start = formRange.first else { return self }
        let offset = first.location - start
        var lookup = self
        lookup.target = part
        lookup.formRange = part.ranges.flatMap { [$0.location - offset, $0.length] }
        return lookup
    }

    /// The card's title (criterion 5).
    public var title: String { target.title }
    public var partOfSpeech: PartOfSpeech? { target.partOfSpeech }
    /// Door 2 key the card looks up and saves by.
    public var key: String { target.key }
}
