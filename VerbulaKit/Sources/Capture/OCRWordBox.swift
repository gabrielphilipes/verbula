import CoreGraphics
import CoreText
import Foundation

/// P4's image underline ends at the word (review, `p4-a`): Vision gives the box of its whole token,
/// so "path," and "shared." come with their punctuation. The word's part of that box is found by
/// the share of the token's width that the text before the word and the word itself take, measured
/// in the system font.
public enum OCRWordBox {
    /// `box` (normalized, horizontal line) narrowed from the whole `token` to `word`, the part of it
    /// at `wordRange`. A word that is the whole token keeps its box.
    public static func narrowed(_ box: CGRect, token: String, wordRange: Range<String.Index>) -> CGRect {
        let word = token[wordRange]
        guard word.count < token.count else { return box }
        let total = width(of: token)
        guard total > 0 else { return box }
        let before = width(of: String(token[..<wordRange.lowerBound]))
        let inside = width(of: String(word))
        return CGRect(
            x: box.minX + box.width * before / total,
            y: box.minY,
            width: box.width * inside / total,
            height: box.height
        )
    }

    /// The whitespace-delimited token of `string` that contains `range`.
    public static func token(around range: Range<String.Index>, in string: String) -> Range<String.Index> {
        var start = range.lowerBound
        while start > string.startIndex, !string[string.index(before: start)].isWhitespace {
            start = string.index(before: start)
        }
        var end = range.upperBound
        while end < string.endIndex, !string[end].isWhitespace {
            end = string.index(after: end)
        }
        return start..<end
    }

    private static func width(of text: String) -> CGFloat {
        guard !text.isEmpty else { return 0 }
        let font = CTFontCreateUIFontForLanguage(.system, 20, nil) ?? CTFontCreateWithName("Helvetica" as CFString, 20, nil)
        let attributed = NSAttributedString(string: text, attributes: [kCTFontAttributeName as NSAttributedString.Key: font])
        return CGFloat(CTLineGetTypographicBounds(CTLineCreateWithAttributedString(attributed), nil, nil, nil))
    }
}
