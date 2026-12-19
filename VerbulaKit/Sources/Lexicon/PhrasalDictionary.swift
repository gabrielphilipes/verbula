import Foundation

/// Criterion 31: the dictionary of a phrasal or an expression is its entry in the "PHRASAL VERBS"
/// section of the first verb's entry (`DCSCopyTextDefinition` of "give" has "give up 1 cease making
/// an effort…"); `nil` when the section does not have it, and the card hides the section.
public enum PhrasalDictionary {
    /// The text of the entry `expression` ("give up") in `definition`, the plain text of the entry of
    /// `verb` ("give"), without the headword: "1 cease making an effort; …".
    public static func entry(for expression: String, verb: String, in definition: String) -> String? {
        let expression = expression.lowercased()
        let verb = verb.lowercased()
        guard expression.hasPrefix(verb + " "),
              let start = definition.range(of: "PHRASAL VERBS")
        else { return nil }
        var section = definition[start.upperBound...]
        // The section ends where the entry's next block starts.
        for end in [" DERIVATIVES ", " ORIGIN ", " USAGE "] {
            if let range = section.range(of: end) { section = section[..<range.lowerBound] }
        }
        let text = String(section)
        let lower = text.lowercased()
        // Headwords start the section or follow the end of a sentence (". ", "!” ").
        var heads: [String.Index] = []
        var search = lower.startIndex
        while let found = lower.range(of: verb + " ", range: search..<lower.endIndex) {
            if isEntryStart(found.lowerBound, in: lower) { heads.append(found.lowerBound) }
            search = found.upperBound
        }
        for (index, head) in heads.enumerated() {
            guard lower[head...].hasPrefix(expression + " ") else { continue }
            let bodyStart = lower.index(head, offsetBy: expression.count)
            let end = index + 1 < heads.count ? heads[index + 1] : lower.endIndex
            let body = text[bodyStart..<end].trimmingCharacters(in: .whitespaces)
            // "give up on (give up on …)" is a longer headword, not "give up".
            if continuesHeadword(body) { continue }
            return body.isEmpty ? nil : body
        }
        return nil
    }

    private static func isEntryStart(_ index: String.Index, in text: String) -> Bool {
        let before = text[..<index].trimmingCharacters(in: .whitespaces)
        guard let last = before.last else { return true }
        if ".!?".contains(last) { return true }
        if "”’\"".contains(last), let previous = before.dropLast().last { return ".!?".contains(previous) }
        return false
    }

    /// Whether `body` starts with one more word of a headword: a word followed by the usage
    /// "(…)", the pronunciation "| … |" or a sense number.
    private static func continuesHeadword(_ body: String) -> Bool {
        let tokens = body.split(separator: " ", maxSplits: 2)
        guard tokens.count >= 2, let first = tokens[0].first, first.isLetter else { return false }
        let next = tokens[1]
        return next.hasPrefix("(") || next.hasPrefix("|") || next.allSatisfy(\.isNumber)
    }
}
