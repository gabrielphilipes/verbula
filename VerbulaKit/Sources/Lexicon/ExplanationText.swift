import Foundation

/// The explanation as `WordEntry.explanation` stores it (door 1): simple Markdown with paragraphs
/// and a "- " list of examples, so phase 2b edits it as one text. Built from what the model has
/// written so far, so every streaming snapshot is a valid text (criterion 14).
public enum ExplanationText {
    /// One block of the explanation, as the card draws it.
    public enum Block: Sendable, Equatable {
        case paragraph(String)
        /// An example in the study language, drawn as an italic list item.
        case example(String)
    }

    /// The false-cognate alert first (`p2-salva`), then the meaning and its usage in one paragraph
    /// (`p2-a`), then the examples. Empty parts are left out.
    public static func markdown(falseCognate: String?, meaning: String?, usage: String?, examples: [String]) -> String {
        func clean(_ text: String?) -> String {
            (text ?? "").replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
        }
        let body = [clean(meaning), clean(usage)].filter { !$0.isEmpty }.joined(separator: " ")
        let paragraphs = [clean(falseCognate), body].filter { !$0.isEmpty }
        let list = examples.map(clean).filter { !$0.isEmpty }.map { "- " + $0 }.joined(separator: "\n")
        return (paragraphs + (list.isEmpty ? [] : [list])).joined(separator: "\n\n")
    }

    /// The blocks of a stored or streaming explanation: lines starting with "- " (or "* ") are
    /// examples; other lines are paragraphs.
    public static func blocks(of markdown: String) -> [Block] {
        markdown.split(whereSeparator: \.isNewline).compactMap { line in
            let text = line.trimmingCharacters(in: .whitespaces)
            if text.hasPrefix("- ") || text.hasPrefix("* ") {
                let example = text.dropFirst(2).trimmingCharacters(in: .whitespaces)
                return example.isEmpty ? nil : .example(example)
            }
            return text.isEmpty ? nil : .paragraph(text)
        }
    }

    /// "nesta frase: <sentido>" (criterion 12): the model's words in one line, without quotes or a
    /// final period, starting in lowercase unless the word is a proper name or all caps.
    public static func senseLine(_ sense: String, of word: String) -> String {
        let line = sense.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: "\"“”'.")))
        return WordCard.isolatedTranslation(line, of: word)
    }
}
