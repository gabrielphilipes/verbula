import Capabilities
import Foundation

/// O6 · Sua primeira tradução (criterion 45, AD-069): the ready sentence of a study language and the
/// word O6 highlights in it. Only en, es, fr, de, it and Portuguese (pt-BR, pt-PT) have one; any
/// other study language has no O6 and the onboarding ends on O5. German and Italian highlight an
/// infinitive because the `NLTagger` gives no lemma there.
public struct FirstTranslation: Sendable, Equatable {
    /// The sentence in the study language, as O6 shows it and as the context is saved.
    public let sentence: String
    /// The highlighted word, exactly as written in `sentence`.
    public let word: String

    public init(sentence: String, word: String) {
        self.sentence = sentence
        self.word = word
    }

    /// UTF-16 range of `word` in `sentence`.
    public var wordRange: NSRange {
        (sentence as NSString).range(of: word)
    }

    /// The sentences by canonical study tag (`LanguageTag`).
    static let sentences: [String: FirstTranslation] = {
        let portuguese = FirstTranslation(sentence: "A reunião foi adiada até segunda ordem.", word: "adiada")
        return [
            "en": FirstTranslation(sentence: "The meeting was postponed until further notice.", word: "postponed"),
            "es": FirstTranslation(sentence: "La reunión se aplazó hasta nuevo aviso.", word: "aplazó"),
            "fr": FirstTranslation(sentence: "La réunion a été reportée jusqu'à nouvel ordre.", word: "reportée"),
            "de": FirstTranslation(sentence: "Wir müssen das Treffen verschieben.", word: "verschieben"),
            "it": FirstTranslation(sentence: "Dobbiamo rinviare la riunione.", word: "rinviare"),
            "pt-BR": portuguese,
            "pt-PT": portuguese,
        ]
    }()

    /// The sentence for a study language tag (any form `LanguageTag` reads); `nil`: no O6.
    public static func sentence(forStudy tag: String?) -> FirstTranslation? {
        guard let tag else { return nil }
        return sentences[LanguageTag.canonical(tag)]
    }

    /// Criteria 46, 53: whether the onboarding has O6 for this study language. `translation` is the
    /// pair's translation as O3 read it (`nil` while unread): anything but "Disponível" drops O6 (Q15).
    public static func isShown(studyTag: String?, translation: FeatureState? = nil) -> Bool {
        guard sentence(forStudy: studyTag) != nil else { return false }
        return translation.map { $0 == .available } ?? true
    }
}
