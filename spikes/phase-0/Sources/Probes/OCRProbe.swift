import CoreGraphics
import CoreText
import Foundation
import Vision

public enum OCRProbe {
    public enum Background: String, CaseIterable, Sendable { case light, dark }

    /// Criterion 4: font sizes in points, rendered at 2x like a Retina capture.
    public static let fontSizes: [CGFloat] = [11, 15, 24]

    /// Renders `text` into an image, wrapping at `width` points. Never a real screen capture (Must never).
    public static func render(_ text: String, fontSize: CGFloat, background: Background, width: CGFloat = 600) -> CGImage {
        let scale: CGFloat = 2
        let font = CTFontCreateUIFontForLanguage(.system, fontSize * scale, nil)!
        let fg = background == .light ? CGColor(gray: 0.1, alpha: 1) : CGColor(gray: 0.92, alpha: 1)
        let bg = background == .light ? CGColor(gray: 1, alpha: 1) : CGColor(gray: 0.12, alpha: 1)
        let attr = NSAttributedString(string: text, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: fg,
        ])
        let setter = CTFramesetterCreateWithAttributedString(attr)
        let pad = 16 * scale
        let w = width * scale
        let fit = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(), nil, CGSize(width: w - 2 * pad, height: .greatestFiniteMagnitude), nil)
        let h = ceil(fit.height) + 2 * pad
        let ctx = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(bg)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        let path = CGPath(rect: CGRect(x: pad, y: pad, width: w - 2 * pad, height: h - 2 * pad), transform: nil)
        CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), path, nil), ctx)
        return ctx.makeImage()!
    }

    public struct WordBox: Sendable {
        public let word: String
        public let box: CGRect?
        public let lineBox: CGRect
    }

    public struct Result: Sendable {
        public let text: String
        public let words: [WordBox]
        public let ms: Int
    }

    public static func recognize(_ image: CGImage, languages: [Lang]) async throws -> Result {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages.map(\.language)
        let start = ContinuousClock.now
        let observations = try await request.perform(on: image)
        let ms = milliseconds(since: start)
        var lines: [String] = []
        var words: [WordBox] = []
        for obs in observations {
            guard let candidate = obs.topCandidates(1).first else { continue }
            lines.append(candidate.string)
            let lineBox = obs.boundingBox.cgRect
            for range in wordRanges(candidate.string) {
                let box = candidate.boundingBox(for: range)?.boundingBox.cgRect
                words.append(WordBox(word: String(candidate.string[range]), box: box, lineBox: lineBox))
            }
        }
        return Result(text: lines.joined(separator: "\n"), words: words, ms: ms)
    }

    /// Word ranges with NaturalLanguage-free splitting: whitespace for spaced scripts; for Japanese,
    /// the caller compares characters, and words come from `NLTokenizer` (see `tokens`).
    static func wordRanges(_ s: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        s.enumerateSubstrings(in: s.startIndex..<s.endIndex, options: .byWords) { _, r, _, _ in ranges.append(r) }
        return ranges
    }

    /// Fraction of expected units found in order (LCS / expected count).
    /// Words for spaced scripts; characters for Japanese.
    public static func accuracy(expected: String, recognized: String, lang: Lang) -> Double {
        let e = units(expected, lang), r = units(recognized, lang)
        guard !e.isEmpty else { return 0 }
        return Double(lcs(e, r)) / Double(e.count)
    }

    static func units(_ s: String, _ lang: Lang) -> [String] {
        if lang == .ja {
            return s.filter { !$0.isWhitespace && !$0.isPunctuation && !"。、？！「」".contains($0) }.map(String.init)
        }
        var out: [String] = []
        s.enumerateSubstrings(in: s.startIndex..<s.endIndex, options: .byWords) { w, _, _, _ in if let w { out.append(w.lowercased()) } }
        return out
    }

    static func lcs(_ a: [String], _ b: [String]) -> Int {
        var prev = [Int](repeating: 0, count: b.count + 1)
        for x in a {
            var cur = [Int](repeating: 0, count: b.count + 1)
            for (j, y) in b.enumerated() { cur[j + 1] = x == y ? prev[j] + 1 : max(prev[j + 1], cur[j]) }
            prev = cur
        }
        return prev[b.count]
    }
}
