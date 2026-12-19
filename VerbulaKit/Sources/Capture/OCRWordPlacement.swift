import CoreGraphics
import Foundation

/// A recognized word with a box, placed in `OCRResult.text` (2a criterion 32): `range` is UTF-16, the
/// unit of `WordTarget`; `box` is normalized to the image with the origin at the bottom-left, as Vision
/// reports it.
public struct OCRPlacedWord: Sendable, Equatable {
    public let range: NSRange
    public let box: CGRect

    public init(range: NSRange, box: CGRect) {
        self.range = range
        self.box = box
    }
}

extension OCRResult {
    /// Every word that has a box, with its place in `text`, in reading order. `text` joins the
    /// trimmed lines in order (`OCRTextAssembly.assemble`), so each line is found after the previous
    /// one, and each word after the previous word of its line. Words without a box are left out.
    public var placedWords: [OCRPlacedWord] {
        let text = self.text as NSString
        var placed: [OCRPlacedWord] = []
        var cursor = 0
        for line in lines {
            let trimmed = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let lineRange = text.range(
                of: trimmed, options: .literal, range: NSRange(location: cursor, length: text.length - cursor)
            )
            guard lineRange.location != NSNotFound else { continue }
            cursor = NSMaxRange(lineRange)
            var wordCursor = lineRange.location
            for word in line.words {
                guard let box = word.box, !word.text.isEmpty else { continue }
                let range = text.range(
                    of: word.text, options: .literal,
                    range: NSRange(location: wordCursor, length: NSMaxRange(lineRange) - wordCursor)
                )
                guard range.location != NSNotFound else { continue }
                wordCursor = NSMaxRange(range)
                placed.append(OCRPlacedWord(range: range, box: box))
            }
        }
        return placed
    }
}

extension [OCRPlacedWord] {
    /// The boxes of the words that share at least one character with `range` (a word of `text`,
    /// possibly cut in two lines by a hyphen).
    public func boxes(overlapping range: NSRange) -> [CGRect] {
        filter { NSIntersectionRange($0.range, range).length > 0 }.map(\.box)
    }
}
