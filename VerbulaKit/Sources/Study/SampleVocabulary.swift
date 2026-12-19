#if DEBUG
import Capabilities
import Foundation
import Lexicon
import Translate

/// Phase 2a S7 (criteria 38, 39): the words the canvas frames draw, with their contexts, for the
/// Dev build's P0 item "Semear vocabulário de exemplo". Debug only: the Release build has neither
/// the list nor the rule. Everything goes through `Vocabulary.save`, so the seed obeys the same
/// rules as "Salvar" (fetch before insert, write before reporting).
public enum SampleVocabulary {
    /// One sentence a sample word was found in.
    public struct Context: Sendable {
        public let sentence: String
        public let sentenceTranslation: String
        /// The word's parts as they appear in `sentence`, in reading order ("figure", "out").
        public let parts: [String]
        public let source: RecordSource
        public let date: Date
    }

    /// A sample word: what the frames show for it.
    public struct Word: Sendable {
        /// Dictionary form; its words are the parts of the key (`GroupingKey`).
        public let lemma: String
        public let partOfSpeech: PartOfSpeech?
        public let translation: String
        public let definition: String?
        public let explanation: String?
        public let contexts: [Context]

        /// Door 2 key, the one a click on the word in the frames' texts produces.
        public var key: String {
            GroupingKey.make(lemma.split(separator: " ").map { (lemma: String($0), form: String($0)) })
        }
    }

    /// What a run did, by lemma.
    public struct Result: Sendable, Equatable {
        public let added: [String]
        public let skipped: [String]
    }

    public enum SeedError: Error, Equatable {
        /// The samples are English; seeding another study language would save words in the wrong
        /// language (Must never "Palavra no idioma errado").
        case notEnglish
        /// A sample's parts are not in its sentence (a typo in `words`).
        case partNotInSentence(String)
    }

    /// Criterion 38: saves every sample word that is not in `studyLanguageID` yet, each with all of
    /// its contexts, and skips the ones already saved (so running it twice changes nothing).
    @MainActor
    public static func seed(into vocabulary: Vocabulary, studyLanguageID: UUID, pair: LanguagePair) throws -> Result {
        guard pair.study.languageCode == .english else { throw SeedError.notEnglish }
        var added: [String] = []
        var skipped: [String] = []
        for word in words {
            if vocabulary.word(key: word.key, studyLanguageID: studyLanguageID) != nil {
                skipped.append(word.lemma)
                continue
            }
            for context in word.contexts {
                let lookup = try lookup(for: word, in: context, studyLanguageID: studyLanguageID, pair: pair)
                try vocabulary.save(VocabularySave(
                    lookup: lookup,
                    translation: word.translation,
                    sentenceTranslation: context.sentenceTranslation,
                    definition: word.definition,
                    explanation: word.explanation
                ))
            }
            added.append(word.lemma)
        }
        return Result(added: added, skipped: skipped)
    }

    static func lookup(for word: Word, in context: Context, studyLanguageID: UUID, pair: LanguagePair) throws -> WordLookup {
        let text = context.sentence as NSString
        var ranges: [NSRange] = []
        var searchFrom = 0
        for part in context.parts {
            let range = text.range(
                of: part, options: [.caseInsensitive],
                range: NSRange(location: searchFrom, length: text.length - searchFrom)
            )
            guard range.location != NSNotFound else { throw SeedError.partNotInSentence(part) }
            ranges.append(range)
            searchFrom = NSMaxRange(range)
        }
        let contiguous = zip(ranges, ranges.dropFirst()).allSatisfy { NSMaxRange($0) + 1 == $1.location }
        let form = contiguous
            ? text.substring(with: NSRange(location: ranges[0].location, length: NSMaxRange(ranges[ranges.count - 1]) - ranges[0].location))
            : ranges.map { text.substring(with: $0) }.joined(separator: " … ")
        let target = WordTarget(
            ranges: ranges, form: form, title: word.lemma, partOfSpeech: word.partOfSpeech,
            key: word.key, sentenceRange: NSRange(location: 0, length: text.length)
        )
        guard let lookup = WordLookup(
            target: target, in: context.sentence, pair: pair, studyLanguageID: studyLanguageID,
            source: context.source, date: context.date
        ) else { throw SeedError.partNotInSentence(word.lemma) }
        return lookup
    }

    /// December 2026, the month the frames are dated in, at `hour:minute` local time.
    private static func day(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        let components = DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute)
        return Calendar(identifier: .gregorian).date(from: components) ?? Date(timeIntervalSince1970: 0)
    }

    private static let safari = RecordSource(origin: .selection, appName: "Safari")
    private static let capture = RecordSource(origin: .capture)

    /// The words of criterion 38. Sentences, translations, definitions and explanations come from
    /// `p1-b`, `p2-a`, `p2-salva`, `j2-*` and `j4-*`; deploy, thorough, rely on and bottleneck have
    /// no sentence in any frame, so theirs are written here in the frames' work-chat tone.
    public static let words: [Word] = [
        Word(
            lemma: "figure out", partOfSpeech: .verb, translation: "descobrir, entender",
            definition: "to solve or understand something after thinking about it",
            explanation: "Informal e muito comum no trabalho. Combina com how, why, what. Exemplo: “I'll figure out a way.”",
            contexts: [
                Context(
                    sentence: "I couldn't figure it out from the error message alone.",
                    sentenceTranslation: "Não consegui entender só pela mensagem de erro.",
                    parts: ["figure", "out"], source: capture, date: day(9, 9, 30)
                ),
                Context(
                    sentence: "We need to figure out why the build keeps failing.",
                    sentenceTranslation: "Precisamos descobrir por que o build continua falhando.",
                    parts: ["figure", "out"], source: safari, date: day(14, 10, 42)
                ),
                Context(
                    sentence: "Let me figure out the best time for the call.",
                    sentenceTranslation: "Deixa eu ver qual o melhor horário para a ligação.",
                    parts: ["figure", "out"], source: .typed, date: day(15, 11, 5)
                ),
            ]
        ),
        Word(
            lemma: "deploy", partOfSpeech: .verb, translation: "implantar", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "We deploy the new version every Friday.",
                sentenceTranslation: "Implantamos a nova versão toda sexta-feira.",
                parts: ["deploy"], source: .typed, date: day(10, 15, 20)
            )]
        ),
        Word(
            lemma: "thorough", partOfSpeech: .adjective, translation: "minucioso", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "Thanks for the thorough review of the pull request.",
                sentenceTranslation: "Obrigado pela revisão minuciosa do pull request.",
                parts: ["thorough"], source: .typed, date: day(11, 9, 50)
            )]
        ),
        Word(
            lemma: "eventually", partOfSpeech: .adverb, translation: "no fim, por fim",
            definition: "In the end, especially after a long delay or series of problems.",
            explanation: "Falso cognato: não quer dizer “eventualmente” (às vezes), e sim “no fim das contas”.",
            contexts: [Context(
                sentence: "Eventually, we moved the service to a new cluster.",
                sentenceTranslation: "Por fim, movemos o serviço para um novo cluster.",
                parts: ["Eventually"], source: .typed, date: day(16, 11, 48)
            )]
        ),
        Word(
            lemma: "outage", partOfSpeech: .noun, translation: "interrupção", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "The outage was caused by a misconfigured load balancer.",
                sentenceTranslation: "A interrupção foi causada por um balanceador mal configurado.",
                parts: ["outage"], source: .typed, date: day(16, 17, 3)
            )]
        ),
        Word(
            lemma: "rely on", partOfSpeech: .verb, translation: "depender de", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "We rely on the cache to keep the app fast.",
                sentenceTranslation: "Dependemos do cache para manter o app rápido.",
                parts: ["rely", "on"], source: .typed, date: day(12, 14, 10)
            )]
        ),
        Word(
            lemma: "bottleneck", partOfSpeech: .noun, translation: "gargalo", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "The database is the bottleneck during peak hours.",
                sentenceTranslation: "O banco de dados é o gargalo nos horários de pico.",
                parts: ["bottleneck"], source: .typed, date: day(13, 16, 25)
            )]
        ),
        Word(
            lemma: "on the same page", partOfSpeech: nil, translation: "alinhados", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "Can we get on the same page about the deadline?",
                sentenceTranslation: "Podemos nos alinhar sobre o prazo?",
                parts: ["on the same page"], source: .typed, date: day(14, 16, 30)
            )]
        ),
        Word(
            lemma: "skim", partOfSpeech: .verb, translation: "ler por cima", definition: nil, explanation: nil,
            contexts: [Context(
                sentence: "Please skim the doc before the call.",
                sentenceTranslation: "Por favor, dê uma lida rápida no documento antes da ligação.",
                parts: ["skim"], source: .typed, date: day(16, 14, 20)
            )]
        ),
        Word(
            lemma: "backlog", partOfSpeech: .noun, translation: "acúmulo de pendências",
            definition: "An accumulation of uncompleted work or matters needing to be dealt with.",
            explanation: "Usado no trabalho para o que ficou acumulado e ainda precisa ser feito. Tom neutro, comum em tecnologia.",
            contexts: [Context(
                sentence: "The rollout was delayed because the backlog kept growing faster than we could ship fixes.",
                sentenceTranslation: "O lançamento foi adiado porque o acúmulo de pendências crescia mais rápido do que conseguíamos entregar correções.",
                parts: ["backlog"], source: .typed, date: day(17, 9, 15)
            )]
        ),
    ]
}
#endif
