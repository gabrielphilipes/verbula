import NaturalLanguage

public enum LanguageDetectionProbe {
    public struct Case: Sendable {
        public let text: String
        public let expected: Lang
        public let kind: String
    }

    /// Criterion 3: 10 sentences per language, 3 of them short (<= 3 words);
    /// pt-BR has 2 with English technical terms inside Portuguese.
    public static let cases: [Case] = {
        func c(_ t: String, _ l: Lang, _ k: String = "frase") -> Case { Case(text: t, expected: l, kind: k) }
        return [
            c("O tempo hoje está ótimo para caminhar no parque.", .ptBR),
            c("Você pode me mandar o arquivo até sexta-feira?", .ptBR),
            c("A reunião foi adiada para a semana que vem.", .ptBR),
            c("Comprei pão, leite e café na padaria da esquina.", .ptBR),
            c("Não consegui dormir por causa do barulho da obra.", .ptBR),
            c("bug no deploy", .ptBR, "curta + termos en"),
            c("obrigado", .ptBR, "curta"),
            c("tudo bem?", .ptBR, "curta"),
            c("Precisamos fazer o merge da branch antes do release.", .ptBR, "termos en"),
            c("O pipeline quebrou depois do último commit no backend.", .ptBR, "termos en"),

            c("The weather today is great for a walk in the park.", .en),
            c("Could you send me the file by Friday?", .en),
            c("The meeting was moved to next week.", .en),
            c("I bought bread, milk and coffee at the corner bakery.", .en),
            c("I couldn't sleep because of the construction noise.", .en),
            c("Please review my pull request when you have time.", .en),
            c("She has been working here for almost ten years.", .en),
            c("ok", .en, "curta"),
            c("thanks a lot", .en, "curta"),
            c("see you", .en, "curta"),

            c("今日は公園を散歩するのにとても良い天気です。", .ja),
            c("金曜日までにファイルを送ってもらえますか？", .ja),
            c("会議は来週に延期されました。", .ja),
            c("角のパン屋でパンと牛乳とコーヒーを買いました。", .ja),
            c("工事の音のせいで眠れませんでした。", .ja),
            c("時間があるときにプルリクエストを確認してください。", .ja),
            c("彼女はここで十年近く働いています。", .ja),
            c("ありがとう", .ja, "curta"),
            c("はい", .ja, "curta"),
            c("また明日", .ja, "curta"),
        ]
    }()

    public struct Result: Sendable {
        public let item: Case
        public let detected: String?
        public let confidence: Double
        public var correct: Bool { detected.map { matches($0, item.expected) } ?? false }
    }

    static func matches(_ detected: String, _ lang: Lang) -> Bool {
        switch lang {
        case .ptBR: detected.hasPrefix("pt")
        case .en: detected == "en"
        case .ja: detected == "ja"
        }
    }

    /// Detection constrained to the study pair, as the app would do it (F2.3).
    public static func detect(_ text: String, among langs: [Lang]) -> (String?, Double) {
        let r = NLLanguageRecognizer()
        r.languageConstraints = langs.map { $0 == .ptBR ? .portuguese : NLLanguage($0.rawValue) }
        r.processString(text)
        guard let best = r.dominantLanguage else { return (nil, 0) }
        return (best.rawValue, r.languageHypotheses(withMaximum: 1)[best] ?? 0)
    }

    /// Unconstrained detection, for comparison.
    public static func detect(_ text: String) -> (String?, Double) {
        let r = NLLanguageRecognizer()
        r.processString(text)
        guard let best = r.dominantLanguage else { return (nil, 0) }
        return (best.rawValue, r.languageHypotheses(withMaximum: 1)[best] ?? 0)
    }
}
