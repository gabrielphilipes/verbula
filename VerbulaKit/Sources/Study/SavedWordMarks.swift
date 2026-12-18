import Foundation
import Lexicon

/// Criterion 28: which words of a text are already in the vocabulary, drawn with the solid purple
/// underline of `p1-b`. A word counts when its key (door 2) is saved in the study language of the
/// text, so any form of a saved lemma is marked ("ran" once "run" is saved).
public enum SavedWordMarks {
    /// The ranges to underline, in reading order; every part of an expression in parts.
    public static func ranges(of targets: [WordTarget], savedKeys: Set<String>) -> [NSRange] {
        guard !savedKeys.isEmpty else { return [] }
        return targets.filter { savedKeys.contains($0.key) }.flatMap(\.ranges)
    }
}
