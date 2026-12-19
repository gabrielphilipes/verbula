import Capabilities
import CoreGraphics
import CoreText
import Foundation
import os
import Vision

/// The OCR engine behind `TextRecognizer`. The app uses `VisionTextEngine`; tests inject a fake, so the
/// rules (languages, outcome, assembly, warm-up) run without Vision.
public protocol TextRecognitionEngine: Sendable {
    /// Languages the engine can recognize.
    func supportedLanguages() -> [Locale.Language]
    /// Lines in the engine's order, with per-word boxes.
    func recognize(_ image: CGImage, languages: [Locale.Language]) async throws -> [OCRLine]
}

/// Result of recognizing a capture (criterion 22).
public enum RecognitionOutcome: Sendable {
    /// Text was found: show it and translate it.
    case text(OCRResult)
    /// Nothing readable, or the OCR failed: the P4 shows "Nenhum texto encontrado na área marcada."
    /// `error` is what to log, when there was one; nothing goes to the history.
    case noText(error: (any Error)?)
}

/// Recognizes text in a capture with the pair's two languages (criteria 17, 21, 22, 27).
public struct TextRecognizer: Sendable {
    private let engine: any TextRecognitionEngine

    private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "capture")

    public init(engine: any TextRecognitionEngine = VisionTextEngine()) {
        self.engine = engine
    }

    /// Languages the OCR can read on this Mac.
    public func supportedLanguages() -> [Locale.Language] {
        engine.supportedLanguages()
    }

    /// The pair's languages the OCR supports, study language first; empty hides the capture entry and
    /// leaves ⌃⌥C unregistered (criterion 27).
    public func recognitionLanguages(for pair: LanguagePair) -> [Locale.Language] {
        OCRSupport.recognitionLanguages(for: pair, supported: supportedLanguages())
    }

    /// True when the OCR reads at least one of the pair's languages (criterion 27, F3.5).
    public func supportsCapture(for pair: LanguagePair) -> Bool {
        !recognitionLanguages(for: pair).isEmpty
    }

    /// Recognizes `image`. Empty text or an error both end in `.noText`; the error is logged here.
    public func recognize(_ image: CGImage, pair: LanguagePair) async -> RecognitionOutcome {
        let languages = recognitionLanguages(for: pair)
        guard !languages.isEmpty else { return .noText(error: nil) }
        let lines: [OCRLine]
        do {
            lines = try await engine.recognize(image, languages: languages)
        } catch {
            Self.logger.error("OCR failed: \(error, privacy: .public)")
            return .noText(error: error)
        }
        let result = OCRResult(lines: lines)
        guard !result.text.isEmpty else { return .noText(error: nil) }
        return .text(result)
    }

    /// Runs one small OCR request in the background at `.utility` priority, so the first capture after
    /// a boot finds the models loaded (criterion 21, issue #2). Returns at once; the caller never waits.
    @discardableResult
    public func warmUp(pair: LanguagePair) -> Task<Void, Never> {
        let engine = engine
        return Task.detached(priority: .utility) {
            let languages = OCRSupport.recognitionLanguages(for: pair, supported: engine.supportedLanguages())
            guard !languages.isEmpty, let image = TextImage.render("Verbula") else { return }
            let start = ContinuousClock.now
            do {
                _ = try await engine.recognize(image, languages: languages)
                let elapsed = ContinuousClock.now - start
                Self.logger.info("OCR warm-up took \(elapsed.formatted(.units(allowed: [.milliseconds])), privacy: .public)")
            } catch {
                Self.logger.error("OCR warm-up failed: \(error, privacy: .public)")
            }
        }
    }
}

/// Which of the pair's languages the OCR reads (criterion 27). Pure, so it tests without Vision.
public enum OCRSupport {
    /// The supported identifiers to request, study language first (captures are usually in the language
    /// being studied). A pair language matches the same language with any region ("en" → "en-US");
    /// the exact region wins when the engine lists it.
    public static func recognitionLanguages(for pair: LanguagePair, supported: [Locale.Language]) -> [Locale.Language] {
        var result: [Locale.Language] = []
        for language in [pair.study, pair.native] {
            guard let match = match(language, in: supported), !result.contains(match) else { continue }
            result.append(match)
        }
        return result
    }

    private static func match(_ language: Locale.Language, in supported: [Locale.Language]) -> Locale.Language? {
        if let exact = supported.first(where: { $0.maximalIdentifier == language.maximalIdentifier }) {
            return exact
        }
        guard let code = language.languageCode else { return nil }
        let sameLanguage = supported.filter { $0.languageCode == code }
        // Prefer the language's default region ("pt" → "pt-BR" before "pt-PT").
        let defaultRegion = Locale.Language(identifier: code.identifier).maximalIdentifier
        return sameLanguage.first { $0.maximalIdentifier == defaultRegion } ?? sameLanguage.first
    }
}

/// Vision's `RecognizeTextRequest` (macOS 15 Swift API). Per-word boxes as read in the phase 0 probe.
public struct VisionTextEngine: TextRecognitionEngine {
    public init() {}

    public func supportedLanguages() -> [Locale.Language] {
        RecognizeTextRequest().supportedRecognitionLanguages
    }

    public func recognize(_ image: CGImage, languages: [Locale.Language]) async throws -> [OCRLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = languages
        let observations = try await request.perform(on: image)
        return observations.compactMap { observation in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let string = candidate.string
            var words: [OCRWord] = []
            string.enumerateSubstrings(in: string.startIndex..<string.endIndex, options: .byWords) { word, range, _, _ in
                guard let word else { return }
                var box = candidate.boundingBox(for: range)?.boundingBox.cgRect
                // Vision boxes the whole token ("path,"): keep only the word's part of it.
                let token = OCRWordBox.token(around: range, in: string)
                if let wordBox = box, token != range,
                   let tokenBox = candidate.boundingBox(for: token)?.boundingBox.cgRect,
                   wordBox.width >= tokenBox.width * 0.98 {
                    let tokenText = String(string[token])
                    let start = tokenText.index(tokenText.startIndex, offsetBy: string.distance(from: token.lowerBound, to: range.lowerBound))
                    let end = tokenText.index(start, offsetBy: string.distance(from: range.lowerBound, to: range.upperBound))
                    box = OCRWordBox.narrowed(tokenBox, token: tokenText, wordRange: start..<end)
                }
                words.append(OCRWord(text: word, box: box))
            }
            return OCRLine(text: string, box: observation.boundingBox.cgRect, words: words)
        }
    }
}

/// Renders text into a small image in memory: the warm-up input, never a screen capture.
enum TextImage {
    static func render(_ text: String, fontSize: CGFloat = 28, width: Int? = nil) -> CGImage? {
        let font = CTFontCreateUIFontForLanguage(.system, fontSize, nil)
            ?? CTFontCreateWithName("Helvetica" as CFString, fontSize, nil)
        let attributed = NSAttributedString(string: text, attributes: [
            kCTFontAttributeName as NSAttributedString.Key: font,
            kCTForegroundColorAttributeName as NSAttributedString.Key: CGColor(gray: 0.1, alpha: 1),
        ])
        let setter = CTFramesetterCreateWithAttributedString(attributed)
        let padding: CGFloat = 16
        let maxWidth = CGFloat(width ?? 1200) - 2 * padding
        let fit = CTFramesetterSuggestFrameSizeWithConstraints(
            setter, CFRange(), nil, CGSize(width: maxWidth, height: .greatestFiniteMagnitude), nil
        )
        let pixelWidth = width ?? Int(ceil(fit.width + 2 * padding))
        let pixelHeight = Int(ceil(fit.height + 2 * padding))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.setFillColor(CGColor(gray: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))
        let frameRect = CGRect(x: padding, y: padding, width: CGFloat(pixelWidth) - 2 * padding,
                               height: CGFloat(pixelHeight) - 2 * padding)
        CTFrameDraw(CTFramesetterCreateFrame(setter, CFRange(), CGPath(rect: frameRect, transform: nil), nil), context)
        return context.makeImage()
    }
}
