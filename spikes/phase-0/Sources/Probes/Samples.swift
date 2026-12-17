/// Sample texts. Written for the spike; no personal content.
public enum Samples {
    public static func sentence(_ lang: Lang) -> String {
        switch lang {
        case .ptBR: "Eu preciso terminar este relatório antes da reunião de amanhã."
        case .en: "I need to finish this report before tomorrow's meeting."
        case .ja: "明日の会議の前にこの報告書を終わらせる必要があります。"
        }
    }

    /// About 80 words (or the equivalent for Japanese).
    public static func paragraph(_ lang: Lang) -> String {
        switch lang {
        case .ptBR:
            "Quando comecei a estudar inglês de verdade, percebi que traduzia dezenas de frases por dia e esquecia quase todas. O problema não era a falta de tempo, mas a falta de um lugar onde as palavras novas ficassem guardadas com o contexto em que apareceram. Hoje, sempre que encontro um termo desconhecido em um artigo técnico, anoto a frase inteira, procuro o significado e reviso alguns dias depois. Esse hábito simples mudou a forma como leio documentação e respondo e-mails no trabalho."
        case .en:
            "When I started studying English for real, I noticed that I translated dozens of sentences every day and forgot almost all of them. The problem was not a lack of time, but the lack of a place where new words stayed saved with the context in which they appeared. Today, whenever I find an unfamiliar term in a technical article, I write down the whole sentence, look up its meaning and review it a few days later. This simple habit changed how I read documentation and answer emails at work."
        case .ja:
            "本格的に英語を勉強し始めたとき、毎日何十もの文を翻訳しては、そのほとんどを忘れていることに気づきました。問題は時間が足りないことではなく、新しい単語を、それが現れた文脈と一緒に保存しておく場所がないことでした。今では、技術記事で知らない言葉を見つけるたびに、文全体を書き留め、意味を調べ、数日後に復習しています。この単純な習慣が、仕事でドキュメントを読んだりメールに返信したりする方法を変えました。"
        }
    }
}
