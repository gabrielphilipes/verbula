import Capabilities
import Foundation
import Testing
@testable import Lexicon

@Suite("Explanation examples: study language and the word (2a criterion 14, review F1)")
struct ExampleCheckTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    private func target(_ form: String, in text: String) throws -> WordTarget {
        try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == form })
    }

    // The review's real-model outputs for "backlog": Portuguese examples are dropped, with or
    // without the word; English ones with the word are kept.
    @Test func keepsOnlyStudyLanguageExamplesWithTheWord() throws {
        let backlog = try target("backlog", in: "The rollout was delayed because the backlog kept growing.")
        let examples = [
            "O backlog de bugs está crescendo.",
            "A equipe está trabalhando no backlog de atualizações.",
            "As solicitações acumuladas cresceram rapidamente.",
            "As tarefas no backlog estão aumentando.",
            "The backlog is getting longer.",
            "We cleared the support backlog before the release.",
            "The queue kept growing all week.",
        ]
        #expect(ExampleCheck.accepted(examples, for: backlog, pair: Self.pair) == [
            "The backlog is getting longer.",
            "We cleared the support backlog before the release.",
        ])
    }

    @Test func anotherFormOfTheWordCounts() throws {
        let backlog = try target("backlog", in: "The backlog kept growing.")
        #expect(ExampleCheck.accepts("Both teams had huge backlogs after the holidays.", for: backlog, pair: Self.pair))
        let ran = try target("ran", in: "She ran to the station.")
        #expect(ExampleCheck.accepts("He runs every morning before work.", for: ran, pair: Self.pair))
    }

    @Test func aPhrasalNeedsBothWordsInOrder() throws {
        let text = "He gave up after an hour."
        let gave = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == "gave up" || $0.key == "give up" })
        #expect(ExampleCheck.accepts("She never gives up on her students.", for: gave, pair: Self.pair))
        #expect(!ExampleCheck.accepts("She gave the book to her brother.", for: gave, pair: Self.pair))
    }

    @Test func noExampleSurvivesWhenAllAreNative() throws {
        let backlog = try target("backlog", in: "The backlog kept growing.")
        #expect(ExampleCheck.accepted(["O backlog cresceu.", "O backlog de pedidos está atrasado."], for: backlog, pair: Self.pair).isEmpty)
    }
}
