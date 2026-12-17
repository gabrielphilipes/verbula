import Testing
@testable import Probes

/// S4, criterion 10.
@Suite("On-device language model", .serialized)
struct LanguageModelTests {
    static let rec = Recorder(suite: "language-model")

    @Test("explanations and corrections, or the unavailability reason")
    func run() async throws {
        let availability = LanguageModelProbe.availability()
        Self.rec.log("- disponibilidade: \(availability)\n- idiomas do modelo: \(LanguageModelProbe.supportedLanguages().joined(separator: ", "))\n")
        guard LanguageModelProbe.isAvailable, #available(macOS 26.0, *) else {
            // IF not available THEN record the reason and finish without failing.
            #expect(availability.hasPrefix("unavailable") || availability.hasPrefix("requires"))
            return
        }
        for lang in [Lang.en, .ja] {
            Self.rec.log("## Explicações (F4.4) - \(lang.rawValue) → pt-BR\n")
            for (word, sentence) in LanguageModelProbe.words[lang]! {
                do {
                    let r = try await LanguageModelProbe.explain(word, in: sentence)
                    Self.rec.log("### \(word)\n\n- primeiro token: \(r.firstTokenMs) ms; total: \(r.totalMs) ms\n\n```\n\(r.output)\n```\n")
                    #expect(!r.output.isEmpty)
                } catch {
                    Self.rec.log("### \(word)\n\n- erro: \(error)\n")
                }
            }
            Self.rec.log("## Correções (F7.1-F7.2) - \(lang.rawValue)\n")
            for (text, errors) in LanguageModelProbe.texts[lang]! {
                do {
                    let r = try await LanguageModelProbe.correct(text)
                    Self.rec.log("### \(text)\n\n- erros conhecidos: \(errors)\n- primeiro token: \(r.firstTokenMs) ms; total: \(r.totalMs) ms\n\n```\n\(r.output)\n```\n")
                    #expect(!r.output.isEmpty)
                } catch {
                    Self.rec.log("### \(text)\n\n- erro: \(error)\n")
                }
            }
        }
    }
}
