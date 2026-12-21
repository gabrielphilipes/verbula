import Foundation

/// Phase 3b S1 (criteria 2–5, door 1, AD-127, AD-128): the text file Anki 2.1.54+ imports, for the
/// words of one study language.
///
/// - UTF-8 without BOM, `\n` line ends, the headers of door 1, then one line per word with 4 tab
///   separated fields: GUID, front, back, tags.
/// - GUID `verbula-<WordEntry.id lowercased>`: importing again updates the notes in place (Anki docs).
/// - Front: the newest context's sentence with each part of the form in `<b>…</b>`.
/// - Back: lemma, class, translation, sentence translation and explanation joined by `<br>`, each only
///   when present.
/// - Every field is HTML escaped (`& < > "`), line breaks become `<br>` and tabs a space, so no field
///   holds a quote, a tab or a line break and Anki never reads one as CSV quoting (break round H3).
public enum AnkiExport {
    /// `Verbula::<study language>`, e.g. "Verbula::Inglês" (AD-128).
    public static func deckName(studyLanguage: String) -> String {
        "Verbula::\(studyLanguage)"
    }

    /// The whole file. `words` come in the J2 order (newest context first); `className` names a class
    /// as the J2 shows it ("verbo", "phrasal verb").
    public static func file(
        words: [VocabularyWord],
        studyLanguage: String,
        className: (VocabularyClass) -> String
    ) -> String {
        var lines = [
            "#separator:tab",
            "#html:true",
            "#guid column:1",
            "#tags column:4",
            "#deck:\(field(deckName(studyLanguage: studyLanguage)))",
        ]
        for word in VocabularyList.sorted(words) {
            lines.append([
                guid(word.id),
                front(word),
                back(word, className: className),
                tags,
            ].joined(separator: "\t"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// The tag of every note (Assumptions).
    static let tags = "verbula"

    static func guid(_ id: UUID) -> String {
        "verbula-\(id.uuidString.lowercased())"
    }

    /// The newest context with the form in bold; the lemma when a word has no context.
    static func front(_ word: VocabularyWord) -> String {
        guard let context = word.contexts.first else { return field(word.lemma) }
        let sentence = context.sentence as NSString
        let ranges = context.formRanges
            .filter { $0.location != NSNotFound && NSMaxRange($0) <= sentence.length }
            .sorted { $0.location < $1.location }
        var result = ""
        var cursor = 0
        for range in ranges where range.location >= cursor {
            result += field(sentence.substring(with: NSRange(location: cursor, length: range.location - cursor)))
            result += "<b>" + field(sentence.substring(with: range)) + "</b>"
            cursor = NSMaxRange(range)
        }
        result += field(sentence.substring(from: cursor))
        return result
    }

    static func back(_ word: VocabularyWord, className: (VocabularyClass) -> String) -> String {
        let context = word.contexts.first
        let parts: [String?] = [
            word.lemma,
            word.wordClass.map(className),
            word.translation,
            context?.sentenceTranslation,
            word.shownExplanation,
        ]
        return parts
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map(field)
            .joined(separator: "<br>")
    }

    /// HTML escaping plus the line rules of door 1 (criterion 4).
    static func field(_ text: String) -> String {
        var out = ""
        out.reserveCapacity(text.count)
        var previousWasCR = false
        for character in text.unicodeScalars {
            switch character {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\t": out += " "
            case "\r": out += "<br>"
            case "\n": if !previousWasCR { out += "<br>" }
            case "\u{2028}", "\u{2029}": out += "<br>"
            default: out.unicodeScalars.append(character)
            }
            previousWasCR = character == "\r"
        }
        return out
    }
}
