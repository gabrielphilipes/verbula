import NaturalLanguage

/// The word classes P2 names next to the lemma (criterion 5). The raw value is what
/// `WordEntry.partOfSpeech` stores; the app turns each case into its localized name.
public enum PartOfSpeech: String, Sendable, CaseIterable {
    case noun
    case verb
    case adjective
    case adverb
    case pronoun
    case preposition
    case conjunction
    case interjection
    case determiner
    case numeral

    /// The class of an `NLTagger` `.lexicalClass` tag; `nil` for tags P2 does not name (particle,
    /// classifier, idiom, other word, punctuation).
    public init?(_ tag: NLTag) {
        switch tag {
        case .noun: self = .noun
        case .verb: self = .verb
        case .adjective: self = .adjective
        case .adverb: self = .adverb
        case .pronoun: self = .pronoun
        case .preposition: self = .preposition
        case .conjunction: self = .conjunction
        case .interjection: self = .interjection
        case .determiner: self = .determiner
        case .number: self = .numeral
        default: return nil
        }
    }
}
