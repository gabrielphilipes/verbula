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
    /// Copy of the stored FSRS state (phase 3a criterion 22, H4); `nil` = "Nova". The status the J2
    /// shows is computed from it when shown (`ReviewStatus`), never stored here, so it follows the day.
    public let review: ReviewCard?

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
        contexts: [VocabularyContext],
        review: ReviewCard? = nil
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
        self.review = review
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
            contexts: entry.occurrences.map(VocabularyContext.init),
            review: entry.review.flatMap(ReviewCard.init)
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

/// A "Data" item of the filter menu (2b criterion 16): the word has a context from today or the
/// days before it, in the system time zone.
public enum VocabularyPeriod: Sendable, Hashable, CaseIterable {
    /// "Últimos 7 dias": today and the 6 days before it.
    case last7Days
    /// "Últimos 30 dias": today and the 29 days before it.
    case last30Days

    /// How many calendar days the period covers, today included.
    public var days: Int {
        switch self {
        case .last7Days: 7
        case .last30Days: 30
        }
    }
}

/// The filters of the J2 (2b criteria 15-17, 3a criteria 25-26): the chips and the four groups of the
/// filter menu are one state. An empty group does not narrow the list.
public struct VocabularyFilters: Sendable, Equatable {
    /// "Classe" of the menu; "Verbos" is "verbo" + "phrasal verb".
    public var classes: Set<VocabularyClass>
    /// "Origem" of the menu; "Da captura" is "Captura".
    public var origins: Set<RecordOrigin>
    /// "Data" of the menu.
    public var periods: Set<VocabularyPeriod>
    /// "Revisão" of the menu (3a criterion 26); "Vencem hoje" is "Vence hoje" (criterion 25).
    public var statuses: Set<ReviewStatus>

    public init(
        classes: Set<VocabularyClass> = [],
        origins: Set<RecordOrigin> = [],
        periods: Set<VocabularyPeriod> = [],
        statuses: Set<ReviewStatus> = []
    ) {
        self.classes = classes
        self.origins = origins
        self.periods = periods
        self.statuses = statuses
    }

    /// The classes the "Verbos" chip stands for.
    public static let verbClasses: Set<VocabularyClass> = [.partOfSpeech(.verb), .phrasalVerb]

    /// "Todas" is selected only when nothing is marked.
    public var isEmpty: Bool { classes.isEmpty && origins.isEmpty && periods.isEmpty && statuses.isEmpty }

    /// "Vencem hoje" is "Vence hoje" in "Revisão": the same state (3a criteria 25, 26).
    public var dueToday: Bool {
        get { statuses.contains(.dueToday) }
        set { set(ReviewStatus.dueToday, newValue) }
    }

    /// "Verbos" is on while both "verbo" and "phrasal verb" are marked in "Classe"; turning it on
    /// marks both, turning it off unmarks both.
    public var verbs: Bool {
        get { Self.verbClasses.isSubset(of: classes) }
        set {
            if newValue { classes.formUnion(Self.verbClasses) } else { classes.subtract(Self.verbClasses) }
        }
    }

    /// "Da captura" is "Captura" in "Origem".
    public var fromCapture: Bool {
        get { origins.contains(.capture) }
        set { if newValue { origins.insert(.capture) } else { origins.remove(.capture) } }
    }

    /// Whether `wordClass` is marked in "Classe" (a menu item).
    public func contains(_ wordClass: VocabularyClass) -> Bool { classes.contains(wordClass) }

    /// Marks or unmarks one "Classe" item.
    public mutating func set(_ wordClass: VocabularyClass, _ isOn: Bool) {
        if isOn { classes.insert(wordClass) } else { classes.remove(wordClass) }
    }

    /// Marks or unmarks one "Origem" item.
    public mutating func set(_ origin: RecordOrigin, _ isOn: Bool) {
        if isOn { origins.insert(origin) } else { origins.remove(origin) }
    }

    /// Marks or unmarks one "Data" item.
    public mutating func set(_ period: VocabularyPeriod, _ isOn: Bool) {
        if isOn { periods.insert(period) } else { periods.remove(period) }
    }

    /// Marks or unmarks one "Revisão" item.
    public mutating func set(_ status: ReviewStatus, _ isOn: Bool) {
        if isOn { statuses.insert(status) } else { statuses.remove(status) }
    }
}

/// What the J2 list is narrowed by: the search (2b criterion 11) and the filters (criteria 15-17).
public struct VocabularyQuery: Sendable, Equatable {
    /// The search field (2b criterion 11).
    public var text: String
    /// The chips and the filter menu; "Todas" clears them and keeps `text` (2b criterion 17).
    public var filters: VocabularyFilters

    public init(text: String = "", filters: VocabularyFilters = VocabularyFilters()) {
        self.text = text
        self.filters = filters
    }
}

/// Rules of the J2 list (2b criteria 4, 11, 17): search, filters, order and the words a query keeps.
public enum VocabularyList {
    /// The list as shown: the words `query` keeps, in the list's order. `now` and `calendar` decide
    /// what "Últimos 7/30 dias" covers (the system's by default).
    public static func results(
        _ words: [VocabularyWord], matching query: VocabularyQuery, now: Date = .now, calendar: Calendar = .current
    ) -> [VocabularyWord] {
        sorted(words.filter { matches($0, query, now: now, calendar: calendar) })
    }

    /// Whether `word` stays in the list for `query`: the search and every filter group (AND).
    public static func matches(
        _ word: VocabularyWord, _ query: VocabularyQuery, now: Date = .now, calendar: Calendar = .current
    ) -> Bool {
        matches(word, search: query.text) && matches(word, query.filters, now: now, calendar: calendar)
    }

    /// 2b criterion 17: inside a group any marked item will do (OR); across groups all must hold
    /// (AND); an empty group keeps every word. A word with no class never matches a marked "Classe".
    /// "Revisão" (3a criteria 25, 26) reads the status at `now` (`ReviewStatus.of`, criterion 22), so
    /// a word moves into "Vence hoje" at local midnight without a write.
    public static func matches(
        _ word: VocabularyWord, _ filters: VocabularyFilters, now: Date = .now, calendar: Calendar = .current
    ) -> Bool {
        if !filters.classes.isEmpty {
            guard let wordClass = word.wordClass, filters.classes.contains(wordClass) else { return false }
        }
        if !filters.origins.isEmpty, !word.contexts.contains(where: { filters.origins.contains($0.origin) }) {
            return false
        }
        if !filters.periods.isEmpty {
            let inPeriod = filters.periods.contains { period in
                word.contexts.contains { isDate($0.createdAt, in: period, now: now, calendar: calendar) }
            }
            if !inPeriod { return false }
        }
        if !filters.statuses.isEmpty {
            let status = ReviewStatus.of(word.review, day: ReviewDay(now: now, calendar: calendar))
            if !filters.statuses.contains(status) { return false }
        }
        return true
    }

    /// Whether `date` falls on today or one of the `period.days - 1` days before it, by the days of
    /// `calendar` (its time zone) around `now`.
    public static func isDate(_ date: Date, in period: VocabularyPeriod, now: Date, calendar: Calendar) -> Bool {
        let today = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: -(period.days - 1), to: today),
              let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)
        else { return false }
        return date >= start && date < tomorrow
    }

    /// The "Classe" items of the filter menu (2b criterion 16): only the classes `words` have, in the
    /// order of the edit's field (`VocabularyClass.all`).
    public static func classes(in words: [VocabularyWord]) -> [VocabularyClass] {
        let present = Set(words.compactMap(\.wordClass))
        return VocabularyClass.all.filter(present.contains)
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
