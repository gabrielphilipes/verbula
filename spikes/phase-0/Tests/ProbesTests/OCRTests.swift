import CoreGraphics
import Testing
import Vision
@testable import Probes

/// S2, criteria 4 and 5.
@Suite("OCR", .serialized)
struct OCRTests {
    static let rec = Recorder(suite: "ocr")

    @Test("accuracy helper counts words in order")
    func accuracyHelper() {
        #expect(OCRProbe.accuracy(expected: "the quick brown fox", recognized: "the quick brown fox", lang: .en) == 1)
        #expect(OCRProbe.accuracy(expected: "the quick brown fox", recognized: "the quack brown fox", lang: .en) == 0.75)
        #expect(OCRProbe.accuracy(expected: "会議は来週", recognized: "会議は来遇", lang: .ja) == 0.8)
    }

    @Test("supported recognition languages include the pairs")
    func languages() {
        let langs = RecognizeTextRequest().supportedRecognitionLanguages.map(\.minimalIdentifier)
        Self.rec.log("## Idiomas suportados (\(langs.count))\n\n\(langs.joined(separator: ", "))\n")
        #expect(langs.contains("en"))
        #expect(langs.contains("pt"))
        #expect(langs.contains("ja"))
    }

    @Test("accuracy, timing and word boxes", arguments: Lang.allCases)
    func recognize(_ lang: Lang) async throws {
        Self.rec.log("## \(lang.rawValue)\n\n| fonte | fundo | acerto | tempo | palavras | com caixa | caixa por palavra |\n| --- | --- | --- | --- | --- | --- | --- |")
        let text = Samples.paragraph(lang)
        var samples: [String] = []
        for size in OCRProbe.fontSizes {
            for bg in OCRProbe.Background.allCases {
                let image = OCRProbe.render(text, fontSize: size, background: bg)
                let r = try await OCRProbe.recognize(image, languages: [lang])
                let acc = OCRProbe.accuracy(expected: text, recognized: r.text, lang: lang)
                let withBox = r.words.filter { $0.box != nil }
                // A word box narrower than 90% of its line is a real per-word box, not the line box.
                let perWord = withBox.filter { $0.box!.width < $0.lineBox.width * 0.9 }
                Self.rec.log("| \(Int(size)) pt | \(bg.rawValue) | \(String(format: "%.0f%%", acc * 100)) | \(r.ms) ms | \(r.words.count) | \(withBox.count) | \(perWord.count) |")
                if size == 15 && bg == .light { samples.append(r.text) }

                // Criterion 5: every recognized word has a bounding box.
                #expect(withBox.count == r.words.count, "\(lang) \(size)pt \(bg): words without a box")
                #expect(!r.text.isEmpty)
            }
        }
        Self.rec.log("\nTexto reconhecido (15 pt, claro):\n\n```\n\(samples.joined())\n```\n")
    }
}
