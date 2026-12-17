import Testing
@testable import Probes

/// S1, criterion 3.
@Suite("Language detection", .serialized)
struct LanguageDetectionTests {
    static let rec = Recorder(suite: "language-detection")

    @Test("the case list matches criterion 3")
    func caseList() {
        for lang in Lang.allCases {
            let cases = LanguageDetectionProbe.cases.filter { $0.expected == lang }
            #expect(cases.count == 10)
            #expect(cases.filter { $0.text.split(separator: " ").count <= 3 && $0.kind.contains("curta") }.count == 3)
        }
        #expect(LanguageDetectionProbe.cases.filter { $0.expected == .ptBR && $0.kind.contains("termos en") }.count == 3)
    }

    @Test("accuracy per pair, constrained and unconstrained")
    func accuracy() {
        let pairs: [(String, [Lang])] = [("pt-BR ↔ en", [.ptBR, .en]), ("pt-BR ↔ ja", [.ptBR, .ja])]
        for (name, langs) in pairs {
            Self.rec.log("## \(name)\n\n| texto | tipo | esperado | restrito ao par | livre |\n| --- | --- | --- | --- | --- |")
            let cases = LanguageDetectionProbe.cases.filter { langs.contains($0.expected) }
            var hitsConstrained = 0, hitsFree = 0
            for c in cases {
                let (dc, pc) = LanguageDetectionProbe.detect(c.text, among: langs)
                let (df, pf) = LanguageDetectionProbe.detect(c.text)
                let okC = dc.map { LanguageDetectionProbe.matches($0, c.expected) } ?? false
                let okF = df.map { LanguageDetectionProbe.matches($0, c.expected) } ?? false
                hitsConstrained += okC ? 1 : 0
                hitsFree += okF ? 1 : 0
                Self.rec.log("| \(c.text) | \(c.kind) | \(c.expected.rawValue) | \(dc ?? "nil") \(String(format: "%.2f", pc)) \(okC ? "✓" : "✗") | \(df ?? "nil") \(String(format: "%.2f", pf)) \(okF ? "✓" : "✗") |")
            }
            Self.rec.log("\n- acerto restrito: \(hitsConstrained)/\(cases.count); livre: \(hitsFree)/\(cases.count)\n")
            // Sanity: an unambiguous full sentence in each language is detected when constrained to the pair.
            for lang in langs {
                let (d, _) = LanguageDetectionProbe.detect(Samples.sentence(lang), among: langs)
                #expect(d.map { LanguageDetectionProbe.matches($0, lang) } == true, "\(lang) sample sentence")
            }
        }
    }
}
