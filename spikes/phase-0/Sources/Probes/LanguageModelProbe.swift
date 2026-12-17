import Foundation
import FoundationModels

/// S4, criterion 10: F4.4 explanations and F7.1-F7.2 corrections with the on-device model.
public enum LanguageModelProbe {
    public static func availability() -> String {
        guard #available(macOS 26.0, *) else { return "requires macOS 26" }
        switch SystemLanguageModel.default.availability {
        case .available: return "available"
        case .unavailable(let reason): return "unavailable: \(reason)"
        }
    }

    public static var isAvailable: Bool { availability() == "available" }

    public static func supportedLanguages() -> [String] {
        guard #available(macOS 26.0, *) else { return [] }
        return SystemLanguageModel.default.supportedLanguages.map(\.minimalIdentifier).sorted()
    }

    /// Words per study language; each list has a false cognate or slang to stress F4.4.
    public static let words: [Lang: [(word: String, sentence: String)]] = [
        .en: [
            ("actually", "Actually, the meeting was moved to Friday."),
            ("pretend", "He pretended not to see the message."),
            ("deploy", "We deploy to production every Thursday."),
            ("give up", "Don't give up on the project yet."),
            ("awesome", "That talk was awesome."),
        ],
        .ja: [
            ("会議", "会議は来週に延期されました。"),
            ("諦める", "このプロジェクトを諦めるしかなかった。"),
            ("やばい", "この映画、まじでやばい！"),
            ("勉強", "毎日英語を勉強しています。"),
            ("よろしく", "これからよろしくお願いします。"),
        ],
    ]

    /// Texts with known errors (F7.1).
    public static let texts: [Lang: [(text: String, errors: String)]] = [
        .en: [
            ("I have 30 years and I work with software since 2015.", "idade com have; presente perfeito"),
            ("She don't know nothing about the deploy.", "concordância; dupla negação"),
            ("Can you explain me how this works? I am agree.", "explain to me; I agree"),
        ],
        .ja: [
            ("私は昨日学校を行きました。", "partícula に/へ em vez de を"),
            ("これは私の本だです。", "cópula duplicada"),
            ("明日、映画を見ました。", "tempo verbal com 明日"),
        ],
    ]

    public struct Run: Sendable {
        public let firstTokenMs: Int
        public let totalMs: Int
        public let output: String
    }
}

@available(macOS 26.0, *)
@Generable
public struct WordExplanation {
    @Guide(description: "Os significados mais comuns, em português do Brasil")
    public var meanings: [String]
    @Guide(description: "Dois ou três exemplos no idioma estudado, cada um seguido da tradução em português", .count(2...3))
    public var examples: [String]
    @Guide(description: "Registro: formal, informal, gíria ou neutro")
    public var register: String
    @Guide(description: "Combinações comuns (colocações) com a palavra")
    public var collocations: [String]
    @Guide(description: "Alerta de falso cognato com o português, ou vazio se não houver")
    public var falseCognateWarning: String
}

@available(macOS 26.0, *)
@Generable
public struct Correction {
    @Guide(description: "O texto corrigido, no mesmo idioma do original")
    public var corrected: String
    @Guide(description: "Cada correção: trecho original, trecho corrigido e explicação curta em português do Brasil")
    public var fixes: [Fix]
}

@available(macOS 26.0, *)
@Generable
public struct Fix {
    public var original: String
    public var replacement: String
    @Guide(description: "Explicação curta em português do Brasil")
    public var explanation: String
}

@available(macOS 26.0, *)
extension LanguageModelProbe {
    static let instructions = "Você ajuda um brasileiro a estudar idiomas. Responda sempre em português do Brasil, exceto nos exemplos e no texto corrigido."

    public static func explain(_ word: String, in sentence: String) async throws -> Run {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = "Explique a palavra \"\(word)\" como usada na frase: \"\(sentence)\""
        return try await stream(session.streamResponse(to: prompt, generating: WordExplanation.self))
    }

    public static func correct(_ text: String) async throws -> Run {
        let session = LanguageModelSession(instructions: instructions)
        let prompt = "Corrija o texto abaixo e explique cada erro.\n\n\(text)"
        return try await stream(session.streamResponse(to: prompt, generating: Correction.self))
    }

    /// Variant with explicit language constraints, to separate prompt wording from model limits.
    public static func correctStrict(_ text: String, language: String) async throws -> Run {
        let session = LanguageModelSession(instructions: """
            Você é um professor de \(language). O aluno escreveu um texto em \(language).
            Corrija os erros gramaticais mantendo o texto em \(language). NUNCA traduza o texto.
            O campo corrected deve estar em \(language). Só as explicações ficam em português do Brasil.
            """)
        return try await stream(session.streamResponse(to: "Texto do aluno: \(text)", generating: Correction.self))
    }

    /// Direct false-cognate question (F4.4).
    public static func falseCognate(_ word: String) async throws -> Run {
        let session = LanguageModelSession(instructions: "Responda em português do Brasil, em uma frase.")
        return try await stream(session.streamResponse(to: "A palavra inglesa \"\(word)\" é um falso cognato para quem fala português? Se for, com qual palavra portuguesa ela costuma ser confundida e qual é o significado real?"))
    }

    static func stream<C: Generable>(_ stream: sending LanguageModelSession.ResponseStream<C>) async throws -> Run {
        let start = ContinuousClock.now
        var first: Int?
        var last = ""
        for try await snapshot in stream {
            if first == nil { first = milliseconds(since: start) }
            last = String(describing: snapshot.content)
        }
        return Run(firstTokenMs: first ?? -1, totalMs: milliseconds(since: start), output: last)
    }
}
