import Foundation

/// One paragraph of the J3 text: a line of the editor, without its line break (Q11: everything runs
/// paragraph by paragraph, so the breaks never change).
public struct Paragraph: Sendable, Equatable {
    /// UTF-16 range in the whole text.
    public let range: NSRange
    public let text: String

    /// Criterion 4: an empty paragraph or one with only spaces is never sent.
    public var isBlank: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

public enum Paragraphs {
    /// The paragraphs of `text` in order, blank ones included (their ranges keep the others in place).
    public static func split(_ text: String) -> [Paragraph] {
        let string = text as NSString
        var paragraphs: [Paragraph] = []
        string.enumerateSubstrings(
            in: NSRange(location: 0, length: string.length),
            options: [.byParagraphs]
        ) { substring, range, _, _ in
            paragraphs.append(Paragraph(range: range, text: substring ?? ""))
        }
        return paragraphs
    }
}
