import AVFoundation
import NaturalLanguage
import Testing
@testable import Probes

/// S3, criteria 7-9.
@Suite("Lexicon", .serialized)
struct LexiconTests {
    static let rec = Recorder(suite: "lexicon")

    @Test("lemma and lexical class in context")
    func lemmas() {
        for lang in Lang.allCases {
            Self.rec.log("## \(lang.rawValue) - esquemas: \(LexiconProbe.schemes(lang).joined(separator: ", "))\n")
            Self.rec.log("| frase | palavra | lema | esperado | classe |\n| --- | --- | --- | --- | --- |")
            for c in LexiconProbe.words where c.lang == lang {
                let tags = LexiconProbe.tag(c.sentence, lang)
                let t = tags.first { $0.token == c.word }
                let lemma = t?.lemma ?? "sem lema"
                let mark = t?.lemma == nil ? "" : (t?.lemma?.lowercased() == c.expectedLemma ? " ✓" : " ✗")
                Self.rec.log("| \(c.sentence) | \(c.word) | \(lemma)\(mark) | \(c.expectedLemma ?? "-") | \(t?.lexicalClass ?? "?") |")
                if t == nil {
                    Self.rec.log("|  | tokens: \(tags.map(\.token).joined(separator: " / ")) |  |  |  |")
                }
            }
            Self.rec.log("")
        }
        // Strong case: English irregular verb lemmatized in context.
        let ran = LexiconProbe.tag("She ran to the station this morning.", .en).first { $0.token == "ran" }
        #expect(ran?.lemma == "run")
        #expect(ran?.lexicalClass == NLTag.verb.rawValue)
    }

    @Test("dictionary definitions")
    func definitions() {
        for lang in Lang.allCases {
            Self.rec.log("## Definições \(lang.rawValue)\n")
            for word in LexiconProbe.definitionWords[lang]! {
                if let def = LexiconProbe.definition(word) {
                    let (dl, _) = LanguageDetectionProbe.detect(def)
                    let head = String(def.prefix(200)).replacingOccurrences(of: "\n", with: " ")
                    Self.rec.log("- **\(word)** - texto em \(dl ?? "?"), \(def.count) caracteres: \(head)")
                } else {
                    Self.rec.log("- **\(word)** - sem definição")
                }
            }
            Self.rec.log("")
        }
        #expect(LexiconProbe.definitionWords.values.allSatisfy { $0.count == 5 })
    }

    @Test("voices and slow rate")
    @MainActor
    func speech() async {
        for lang in Lang.allCases {
            let voices = LexiconProbe.voices(lang)
            Self.rec.log("## Vozes \(lang.rawValue) (\(voices.count))\n")
            for v in voices { Self.rec.log("- \(v.name) - \(v.quality) - \(v.identifier)") }
            let normal = await LexiconProbe.synthesizedDuration(Samples.sentence(lang), lang: lang, rate: AVSpeechUtteranceDefaultSpeechRate)
            let slow = await LexiconProbe.synthesizedDuration(Samples.sentence(lang), lang: lang, rate: AVSpeechUtteranceDefaultSpeechRate * 0.6)
            Self.rec.log("\n- frase normal: \(String(format: "%.2f", normal)) s; lenta (0,6×): \(String(format: "%.2f", slow)) s\n")
            #expect(!voices.isEmpty, "\(lang) has no voice")
            #expect(normal > 0)
            #expect(slow > normal, "slow rate should produce longer audio")
        }
    }
}
