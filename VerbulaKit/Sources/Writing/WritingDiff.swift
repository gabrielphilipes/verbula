import Foundation
import NaturalLanguage

/// One change between a paragraph and its corrected version: consecutive words of the original
/// (`range`, UTF-16 in the paragraph) and the text that replaces them.
public struct TextChange: Sendable, Equatable {
    public var range: NSRange
    public var original: String
    public var replacement: String

    public init(range: NSRange, original: String, replacement: String) {
        self.range = range
        self.original = original
        self.replacement = replacement
    }
}

/// Criterion 5 (Q2, AD-139): the changes come from comparing the words of the paragraph sent with
/// the words of the corrected paragraph, never from positions the model states. Words are the
/// `NLTokenizer` `.word` tokens of the study language, so spaces, line breaks and punctuation never
/// become a change, and languages without spaces (Japanese, Chinese) compare word by word too.
public enum WritingDiff {
    public static func changes(from original: String, to corrected: String, language: Locale.Language) -> [TextChange] {
        let old = words(in: original, language: language)
        let new = words(in: corrected, language: language)
        let pairs = matches(old.map(\.text), new.map(\.text))

        var changes: [TextChange] = []
        // Walk the gaps between matched words (with sentinels before the first and after the last).
        let anchors = [(-1, -1)] + pairs + [(old.count, new.count)]
        for index in 0..<(anchors.count - 1) {
            let (oldBefore, newBefore) = anchors[index]
            let (oldAfter, newAfter) = anchors[index + 1]
            var oldRun = (oldBefore + 1)..<oldAfter
            var newRun = (newBefore + 1)..<newAfter
            if oldRun.isEmpty && newRun.isEmpty { continue }
            // A word only added or only removed is shown together with a word beside it, so the
            // change has a span to underline and applying it keeps the spaces right.
            if oldRun.isEmpty || newRun.isEmpty {
                if index > 0 {
                    oldRun = oldBefore..<max(oldRun.upperBound, oldBefore + 1)
                    newRun = newBefore..<max(newRun.upperBound, newBefore + 1)
                } else if index + 1 < anchors.count - 1 {
                    oldRun = oldRun.lowerBound..<(oldAfter + 1)
                    newRun = newRun.lowerBound..<(newAfter + 1)
                } else {
                    continue
                }
            }
            let oldRange = span(old[oldRun])
            let newRange = span(new[newRun])
            changes.append(TextChange(
                range: oldRange,
                original: (original as NSString).substring(with: oldRange),
                replacement: (corrected as NSString).substring(with: newRange)
            ))
        }
        return changes
    }

    struct Word {
        let text: String
        let range: NSRange
    }

    static func words(in text: String, language: Locale.Language) -> [Word] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.setLanguage(nlLanguage(for: language))
        return tokenizer.tokens(for: text.startIndex..<text.endIndex).map { range in
            Word(text: String(text[range]), range: NSRange(range, in: text))
        }
    }

    /// The matched word pairs (index in `old`, index in `new`) of a longest common subsequence.
    static func matches(_ old: [String], _ new: [String]) -> [(Int, Int)] {
        guard !old.isEmpty, !new.isEmpty else { return [] }
        var lengths = Array(repeating: Array(repeating: 0, count: new.count + 1), count: old.count + 1)
        for i in stride(from: old.count - 1, through: 0, by: -1) {
            for j in stride(from: new.count - 1, through: 0, by: -1) {
                lengths[i][j] = old[i] == new[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < old.count, j < new.count {
            if old[i] == new[j] {
                pairs.append((i, j))
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }

    private static func span(_ words: ArraySlice<Word>) -> NSRange {
        let first = words.first!.range
        let last = words.last!.range
        return NSRange(location: first.location, length: NSMaxRange(last) - first.location)
    }

    /// `Locale.Language` → `NLLanguage` (Chinese carries the script), as `DirectionDetector`.
    static func nlLanguage(for language: Locale.Language) -> NLLanguage {
        let code = language.languageCode?.identifier ?? language.minimalIdentifier
        if code == "zh" {
            return language.maximalIdentifier.contains("-Hant") ? .traditionalChinese : .simplifiedChinese
        }
        return NLLanguage(rawValue: code)
    }
}

/// Criterion 6 (Q1, Q4): what is never shown as a correction.
public enum CorrectionFilter {
    /// Drops changes whose original and replacement are equal, changes whose span is outside the
    /// paragraph or is not the original, and changes that overlap an earlier one.
    public static func valid(_ changes: [TextChange], in paragraph: String) -> [TextChange] {
        let string = paragraph as NSString
        var kept: [TextChange] = []
        for change in changes.sorted(by: { $0.range.location < $1.range.location }) {
            guard change.original != change.replacement,
                  change.replacement.rangeOfCharacter(from: .newlines) == nil,
                  change.range.location >= 0, change.range.length > 0,
                  NSMaxRange(change.range) <= string.length,
                  string.substring(with: change.range) == change.original
            else { continue }
            if let last = kept.last, NSMaxRange(last.range) > change.range.location { continue }
            kept.append(change)
        }
        return kept
    }
}
