import Capabilities
import Foundation
import Testing
@testable import Lexicon

@Suite("Dictionary, generated texts and the card's sections (2a criteria 12-16)")
struct WordCardSectionsTests {
    static let english = Locale.Language(identifier: "en")
    static let portuguese = Locale.Language(identifier: "pt-BR")

    // Raw entries as `DCSCopyTextDefinition` returned them on 2026-12-18 (External behavior).
    static let backlog = "backlog back·log | ˈbakˌlôɡ, ˈbakˌläɡ | noun an accumulation of something, especially uncompleted work or matters that need to be dealt with: the company took on extra staff to clear the backlog of work. "
    static let eventually = "eventually e·ven·tu·al·ly | əˈven(t)SHəlē, əˈven(t)SH(ə)wəlē | adverb [sentence adverb] in the end, especially after a long delay, dispute, or series of problems: eventually, after midnight, I arrived at the hotel. "
    static let run = "run | rən | verb (runs) (, running | ˈrəniNG |) (past; ran | ran |) (past participle; run | rən |) 1 [no object] move at a speed faster than a walk, never having both or all the feet on the ground at the same time: the dog ran across the road | she ran the last few yards. • run as a sport or for exercise: I run every morning. 2 [no object] move about in a hurried way"
    static let child = "child | CHīld | noun (plural children | ˈCHildr(ə)n |) a young human being below the age of puberty or below the legal age of majority: she'd been playing tennis since she was a child. • a son or daughter of any age"
    static let rely = "rely re·ly | rəˈlī | (rely on/upon) verb (relies, relying, relied) [no object] depend on with full trust or confidence: I know I can rely on your discretion. ORIGIN Middle English"
    static let better = "better 1 bet·ter | ˈbedər | adjective 1 of a more excellent or effective type or quality: hoping for better weather. 2 [predicative] partly recovered"
    static let trabalho = "trabalho s. m. 1 conjunto de atividades, produtivas ou criativas, que o homem exerce para atingir determinado fim <t. manual> | <t. intelectual> 2 atividade profissional regular <t. de tempo integral>"
    static let correr = "correr v. 1 int. imprimir grande velocidade ao deslocamento do corpo, pelo contato rápido dos pés ou das patas com o solo 2 int. deslocar-se no espaço velozmente <naquela pista>"
    static let acumulo = "acúmulo s. m. 1 m.q. acumulação ETIMOLOGIA (sXX) regr. de acumularSINÔNIMOS/VARIANTES ver sinonímia de quantidade"
    static let figure = "figure fig·ure | ˈfiɡyər | noun 1 a number, especially one which forms part of official statistics: official census figures. PHRASAL VERBS figure out understand"
    static let saudade = "saudade sau·da·de | souˈdädə | noun a feeling of longing, melancholy, or nostalgia that is supposedly characteristic of the Portuguese or Brazilian temperament: her songs are based on love poems. ORIGIN Portuguese."

    // Criterion 13
    @Test func firstSenseIsCleaned() {
        #expect(DictionaryLookup.firstSense(of: Self.backlog, term: "backlog")
                == "an accumulation of something, especially uncompleted work or matters that need to be dealt with")
        #expect(DictionaryLookup.firstSense(of: Self.eventually, term: "eventually")
                == "in the end, especially after a long delay, dispute, or series of problems")
        #expect(DictionaryLookup.firstSense(of: Self.run, term: "run")
                == "move at a speed faster than a walk, never having both or all the feet on the ground at the same time")
        #expect(DictionaryLookup.firstSense(of: Self.child, term: "child")
                == "a young human being below the age of puberty or below the legal age of majority")
        #expect(DictionaryLookup.firstSense(of: Self.rely, term: "rely") == "depend on with full trust or confidence")
        #expect(DictionaryLookup.firstSense(of: Self.better, term: "Better") == "of a more excellent or effective type or quality")
        #expect(DictionaryLookup.firstSense(of: Self.trabalho, term: "trabalho")
                == "conjunto de atividades, produtivas ou criativas, que o homem exerce para atingir determinado fim")
        #expect(DictionaryLookup.firstSense(of: Self.correr, term: "correr")
                == "imprimir grande velocidade ao deslocamento do corpo, pelo contato rápido dos pés ou das patas com o solo")
        #expect(DictionaryLookup.firstSense(of: Self.acumulo, term: "acúmulo") == "acumulação")
    }

    @Test func cleanedSenseKeepsNoMarks() throws {
        for (raw, term) in [(Self.backlog, "backlog"), (Self.run, "run"), (Self.trabalho, "trabalho"), (Self.child, "child")] {
            let sense = try #require(DictionaryLookup.firstSense(of: raw, term: term))
            #expect(!sense.contains("|") && !sense.contains("<") && !sense.contains("[") && !sense.contains(":"), "\(sense)")
            #expect(sense.range(of: #"\b\d\b"#, options: .regularExpression) == nil, "\(sense)")
        }
    }

    // An entry about another word (an expression gets its first word's entry) shows nothing.
    @Test func entryOfAnotherWordIsNotUsed() {
        #expect(DictionaryLookup.firstSense(of: Self.figure, term: "figure out") == nil)
        #expect(DictionaryLookup.firstSense(of: "1 repente s. m. 1 ação repentina", term: "de repente") == nil)
        #expect(DictionaryLookup.firstSense(of: "", term: "x") == nil)
    }

    // Criterion 13: the definition's language must be the study language.
    @Test func definitionLanguageIsTheStudyLanguage() {
        #expect(DictionaryLookup.isWritten(Self.backlog, in: Self.english))
        #expect(!DictionaryLookup.isWritten(Self.saudade, in: Self.portuguese))
        #expect(DictionaryLookup.isWritten(Self.trabalho, in: Self.portuguese))
        #expect(!DictionaryLookup.isWritten(Self.trabalho, in: Self.english))
    }

    // Criterion 13 against the system dictionary, when this Mac has it.
    @Test func systemDictionary() {
        if let backlog = DictionaryLookup.definition(of: "backlog", language: Self.english) {
            #expect(backlog == "an accumulation of something, especially uncompleted work or matters that need to be dealt with")
        }
        #expect(DictionaryLookup.definition(of: "saudade", language: Self.portuguese) == nil)
        #expect(DictionaryLookup.definition(of: "食べる", language: Locale.Language(identifier: "ja")) == nil)
    }

    // Criteria 12-16 and Must never "Conteúdo gerado sem selo": every model text has the badge.
    @Test func everyGeneratedSectionHasTheBadge() {
        let generated: [GeneratedText?] = [nil, GeneratedText("", isComplete: false), GeneratedText("x", isComplete: false), GeneratedText("x", isComplete: true)]
        for sense in generated {
            for definition in [nil, "an accumulation"] {
                for explanation in generated {
                    let card = WordCard(title: "backlog", partOfSpeech: .noun, translation: "acúmulo",
                                        senseInSentence: sense, definition: definition, explanation: explanation)
                    for section in card.sections {
                        #expect(section.showsGeneratedBadge == (section.kind != .dictionary))
                    }
                }
            }
        }
    }

    @Test func sectionsAppearInOrderAndDisappearWhenMissing() {
        var card = WordCard(title: "backlog", partOfSpeech: .noun, translation: "acúmulo")
        // Criterion 15: without the model and without a dictionary, only the header.
        #expect(card.sections.isEmpty)
        card.senseInSentence = GeneratedText("", isComplete: false)
        card.explanation = GeneratedText("", isComplete: false)
        // The explanation waits for its first words (skeleton); the sense line has nothing to show.
        #expect(card.sections.map(\.kind) == [.explanation])
        #expect(card.sections.first?.isStreaming == true)
        card.senseInSentence = GeneratedText("acúmulo de pendências", isComplete: true)
        card.definition = "an accumulation"
        card.explanation = GeneratedText("Usado no trabalho.", isComplete: true)
        #expect(card.sections.map(\.kind) == [.senseInSentence, .dictionary, .explanation])
        #expect(card.sections.allSatisfy { !$0.isStreaming })
        // AD-067: an explanation the author emptied is no section.
        card.explanation = GeneratedText("", isComplete: true)
        #expect(card.sections.map(\.kind) == [.senseInSentence, .dictionary])
    }

    // Criterion 14, door 1: the stored Markdown and the blocks the card draws.
    @Test func explanationMarkdownAndBlocks() {
        let markdown = ExplanationText.markdown(
            falseCognate: " ", meaning: "Usado no trabalho para o que ficou acumulado.",
            usage: "Tom neutro,  comum em tecnologia.",
            examples: ["We need to clear the backlog.", "", "There's a two-week backlog of orders"]
        )
        #expect(markdown == """
            Usado no trabalho para o que ficou acumulado. Tom neutro, comum em tecnologia.

            - We need to clear the backlog.
            - There's a two-week backlog of orders
            """)
        #expect(ExplanationText.blocks(of: markdown) == [
            .paragraph("Usado no trabalho para o que ficou acumulado. Tom neutro, comum em tecnologia."),
            .example("We need to clear the backlog."),
            .example("There's a two-week backlog of orders"),
        ])
        let alert = ExplanationText.markdown(
            falseCognate: "Falso cognato: não quer dizer “eventualmente”.", meaning: "No fim.", usage: nil, examples: []
        )
        #expect(ExplanationText.blocks(of: alert) == [.paragraph("Falso cognato: não quer dizer “eventualmente”."), .paragraph("No fim.")])
        // A streaming snapshot with nothing yet is empty.
        #expect(ExplanationText.markdown(falseCognate: nil, meaning: nil, usage: nil, examples: []).isEmpty)
        #expect(ExplanationText.blocks(of: "").isEmpty)
    }

    // Criterion 12: the line reads like the isolated translation.
    @Test func senseLine() {
        #expect(ExplanationText.senseLine(" \"Acúmulo de pendências.\" ", of: "backlog") == "acúmulo de pendências")
        #expect(ExplanationText.senseLine("Londres", of: "London") == "Londres")
    }

    // Criterion 15: without macOS 26 and Apple Intelligence nothing is generated; with them, the
    // streams finish with text (sandbox check, runs only where the model is available).
    @Test func explainerOnThisMac() async throws {
        let pair = LanguagePair(native: Self.portuguese, study: Self.english)
        guard WordExplainer.isAvailable(for: pair) else { return }
        var last = ""
        for try await snapshot in WordExplainer.senseInSentence(word: "backlog", sentence: "The backlog kept growing.", pair: pair) {
            last = snapshot
        }
        #expect(!last.isEmpty)
    }
}
