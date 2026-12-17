import Testing
import Translation
@testable import Probes

/// S1, criterion 1.
@Suite("Translation", .serialized)
struct TranslationTests {
    static let rec = Recorder(suite: "translation")

    @Test("availability, sentence and paragraph per direction", arguments: Direction.all)
    func direction(_ d: Direction) async {
        let status = await TranslationProbe.status(d)
        Self.rec.log("## \(d)\n- status: \(TranslationProbe.describe(status))")
        #expect(status != .unsupported, "\(d) should be supported by the system")

        for (label, text) in [("frase", Samples.sentence(d.source)), ("parágrafo", Samples.paragraph(d.source))] {
            let outcome = await TranslationProbe.translateWithoutView(text, d)
            Self.rec.log("- \(label) (sem view): \(TranslationProbe.describe(outcome))")
            switch outcome {
            case .translated(let out, _):
                #expect(!out.isEmpty)
                #expect(out != text, "translation should differ from the source")
            case .needsDownload:
                #expect(status == .supported)
            case .unsupported, .failed:
                break // recorded; the document reports it
            }
        }
        if status == .installed {
            for line in await TranslationProbe.warmTimings(Samples.paragraph(d.source), d) {
                Self.rec.log("- \(line)")
            }
        }
    }
}
