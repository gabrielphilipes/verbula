import Foundation
import Lexicon
import Translate

/// The class the J2 shows in its tag and that the edit (S3) and the filters (S2) work with (AD-094):
/// a `PartOfSpeech` of the 2a, or "phrasal verb" or "expressão".
public enum VocabularyClass: Sendable, Hashable {
    case partOfSpeech(PartOfSpeech)
    case phrasalVerb
    case expression

    /// Every class of the edit's "Classe" field, in its order (2b criterion 20); "Sem classe" is `nil`.
    public static let all: [VocabularyClass] = PartOfSpeech.allCases.map { .partOfSpeech($0) } + [.phrasalVerb, .expression]

    /// The class of a saved word from `WordEntry.partOfSpeech` and its key. A 2a save writes a
    /// phrasal with the class "verb" (AD-089) and its key has more than one word, so a verb whose key
    /// has a space is a phrasal verb. `nil` without a class or with a value no version wrote.
    public init?(stored: String?, key: String) {
        guard let stored else { return nil }
        switch stored {
        case Self.phrasalVerbValue: self = .phrasalVerb
        case Self.expressionValue: self = .expression
        case Self.plainVerbValue: self = .partOfSpeech(.verb)
        default:
            guard let partOfSpeech = PartOfSpeech(rawValue: stored) else { return nil }
            self = partOfSpeech == .verb && key.contains(" ") ? .phrasalVerb : .partOfSpeech(partOfSpeech)
        }
    }

    /// What `WordEntry.partOfSpeech` stores for this class (the edit, S3).
    public var storedValue: String {
        switch self {
        case .partOfSpeech(let partOfSpeech): partOfSpeech.rawValue
        case .phrasalVerb: Self.phrasalVerbValue
        case .expression: Self.expressionValue
        }
    }

    /// What the edit (S3) stores for this class on the word with `key` (AD-102): `storedValue`, except
    /// "verbo" on a key of more than one word, which is `"plainVerb"`, because `"verb"` there reads
    /// back as "phrasal verb".
    public func storedValue(key: String) -> String {
        if self == .partOfSpeech(.verb), key.contains(" ") { return Self.plainVerbValue }
        return storedValue
    }

    /// The class P2 shows for this one (AD-102): P2 names only the 2a classes, so a phrasal verb is
    /// "verbo" and an expression has no class, as a 2a save shows them (AD-089).
    public var cardPartOfSpeech: PartOfSpeech? {
        switch self {
        case .partOfSpeech(let partOfSpeech): partOfSpeech
        case .phrasalVerb: .verb
        case .expression: nil
        }
    }

    static let phrasalVerbValue = "phrasalVerb"
    static let expressionValue = "expression"
    static let plainVerbValue = "plainVerb"
}

/// One context of a word in the J2 (2b criterion 6): a value copy of an `Occurrence` without its
/// image, which the detail reads on its own (`Vocabulary.imageData(occurrenceID:)`).
public struct VocabularyContext: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let sentence: String
    public let sentenceTranslation: String
    /// The form found in the text ("figured"; "figure … out" for a split expression).
    public let form: String
    /// The parts of the form inside `sentence` (UTF-16), two when the form is split.
    public let formRanges: [NSRange]
    public let origin: RecordOrigin
    public let sourceAppName: String?
    public let createdAt: Date

    public init(
        id: UUID = UUID(),
        sentence: String,
        sentenceTranslation: String,
        form: String,
        formRanges: [NSRange],
        origin: RecordOrigin,
        sourceAppName: String?,
        createdAt: Date
    ) {
        self.id = id
        self.sentence = sentence
        self.sentenceTranslation = sentenceTranslation
        self.form = form
        self.formRanges = formRanges
        self.origin = origin
        self.sourceAppName = sourceAppName
        self.createdAt = createdAt
    }

    init(_ occurrence: Occurrence) {
        let length = (occurrence.sentence as NSString).length
        let numbers = occurrence.formRange
        let ranges = stride(from: 0, to: numbers.count - 1, by: 2).compactMap { index -> NSRange? in
            let range = NSRange(location: numbers[index], length: numbers[index + 1])
            return range.location >= 0 && range.length > 0 && NSMaxRange(range) <= length ? range : nil
        }
        self.init(
            id: occurrence.id,
            sentence: occurrence.sentence,
            sentenceTranslation: occurrence.sentenceTranslation,
            form: occurrence.form,
            formRanges: ranges,
            origin: RecordOrigin(rawValue: occurrence.origin) ?? .typed,
            sourceAppName: occurrence.sourceAppName,
            createdAt: occurrence.createdAt
        )
    }
}

/// One word of the J2 (2b criteria 4-7): a value copy of a `WordEntry` and its contexts.
public struct VocabularyWord: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let studyLanguageID: UUID
    /// Door 2: never changes, even when the lemma is edited (AD-067).
    public let key: String
    public let lemma: String
    public let wordClass: VocabularyClass?
    public let translation: String
    public let definition: String?
    /// `nil` = not generated yet, `""` = removed by the author (AD-067); see `shownExplanation`.
    public let explanation: String?
    public let createdAt: Date
    /// Newest first (2b criterion 6).
    public let contexts: [VocabularyContext]

    public init(
        id: UUID = UUID(),
        studyLanguageID: UUID,
        key: String,
        lemma: String,
        wordClass: VocabularyClass?,
        translation: String,
        definition: String?,
        explanation: String?,
        createdAt: Date,
        contexts: [VocabularyContext]
    ) {
        self.id = id
        self.studyLanguageID = studyLanguageID
        self.key = key
        self.lemma = lemma
        self.wordClass = wordClass
        self.translation = translation
        self.definition = definition
        self.explanation = explanation
        self.createdAt = createdAt
        self.contexts = contexts.sorted { $0.createdAt > $1.createdAt }
    }

    init(_ entry: WordEntry) {
        self.init(
            id: entry.id,
            studyLanguageID: entry.studyLanguageID,
            key: entry.key,
            lemma: entry.lemma,
            wordClass: VocabularyClass(stored: entry.partOfSpeech, key: entry.key),
            translation: entry.translation,
            definition: entry.definition,
            explanation: entry.explanation,
            createdAt: entry.createdAt,
            contexts: entry.occurrences.map(VocabularyContext.init)
        )
    }

    /// The date the list sorts by: the newest context's (2b criterion 4).
    public var latestDate: Date { contexts.first?.createdAt ?? createdAt }

    /// The "Explicação" of the detail; `nil` hides the section, for `nil` and `""` (2b criterion 7).
    public var shownExplanation: String? {
        guard let explanation, !explanation.isEmpty else { return nil }
        return explanation
    }

    /// The "Dicionário" of the detail; `nil` hides the section (2b criterion 7).
    public var shownDefinition: String? {
        guard let definition, !definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return definition
    }
}

/// What the J2 list is narrowed by. S1 has the search; the filters of S2 (chips and the filter
/// menu) are added here and applied in `VocabularyList.matches`.
public struct VocabularyQuery: Sendable, Equatable {
    /// The search field (2b criterion 11).
    public var text: String

    public init(text: String = "") {
        self.text = text
    }
}

/// Rules of the J2 list (2b criteria 4, 11): search, order and the words a query keeps.
public enum VocabularyList {
    /// The list as shown: the words `query` keeps, in the list's order.
    public static func results(_ words: [VocabularyWord], matching query: VocabularyQuery) -> [VocabularyWord] {
        sorted(words.filter { matches($0, query) })
    }

    /// Whether `word` stays in the list for `query`: the search, and (S2) the filters.
    public static func matches(_ word: VocabularyWord, _ query: VocabularyQuery) -> Bool {
        matches(word, search: query.text)
    }

    /// 2b criterion 11: the lemma, a form found, the translation, a context's sentence or its
    /// translation contains `search`, ignoring case and diacritics ("reuniao" finds "reunião",
    /// "FIGURED" finds the form "figured"). An empty search matches everything.
    public static func matches(_ word: VocabularyWord, search: String) -> Bool {
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return true }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive]
        func has(_ text: String) -> Bool { text.range(of: term, options: options) != nil }
        return has(word.lemma) || has(word.translation)
            || word.contexts.contains { has($0.form) || has($0.sentence) || has($0.sentenceTranslation) }
    }

    /// 2b criterion 4: the word with the newest context first; a tie by lemma in alphabetical order
    /// (ignoring case and diacritics), then by id so the order never flickers.
    public static func sorted(_ words: [VocabularyWord]) -> [VocabularyWord] {
        words.sorted { lhs, rhs in
            if lhs.latestDate != rhs.latestDate { return lhs.latestDate > rhs.latestDate }
            switch lhs.lemma.compare(rhs.lemma, options: [.caseInsensitive, .diacriticInsensitive]) {
            case .orderedAscending: return true
            case .orderedDescending: return false
            case .orderedSame: return lhs.id.uuidString < rhs.id.uuidString
            }
        }
    }
}
