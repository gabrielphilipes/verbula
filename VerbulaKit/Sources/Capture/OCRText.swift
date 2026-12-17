import CoreGraphics
import Foundation

/// One recognized word and its box. Boxes are normalized to the image (0...1) with the origin at the
/// bottom-left, as Vision reports them. The P4 keeps them for clickable words (phase 2, AD-013).
public struct OCRWord: Sendable, Equatable {
    public let text: String
    /// `nil` when Vision gave no box for the word.
    public let box: CGRect?

    public init(text: String, box: CGRect?) {
        self.text = text
        self.box = box
    }
}

/// One recognized line, its box and its words.
public struct OCRLine: Sendable, Equatable {
    public let text: String
    public let box: CGRect
    public let words: [OCRWord]

    public init(text: String, box: CGRect, words: [OCRWord] = []) {
        self.text = text
        self.box = box
        self.words = words
    }
}

/// What the OCR read from a capture: lines in reading order and the plain text sent to translation.
public struct OCRResult: Sendable, Equatable {
    /// Non-empty lines in reading order.
    public let lines: [OCRLine]
    /// The lines assembled into plain text (`OCRTextAssembly`).
    public let text: String

    public init(lines: [OCRLine]) {
        let ordered = OCRTextAssembly.readingOrder(lines)
        self.lines = ordered
        self.text = OCRTextAssembly.assemble(ordered)
    }
}

/// Turns Vision's lines into the text the P4 shows and translates.
///
/// - Reading order: side-by-side columns are read one after the other, left to right. A column is a
///   group of lines with an empty vertical strip on each side that holds more than one row, so a
///   single line split in several pieces is not a column. Inside a column (or with no columns), rows
///   go top to bottom; lines whose vertical extents overlap by at least half the shorter one are the
///   same row, read left to right.
/// - Lines of one paragraph join with a space, so a sentence broken across lines translates as one
///   sentence; after a letter followed by "-" the next line joins with no space ("well-" + "known").
///   Between two characters of a script without spaces (Han, Hiragana, Katakana) no space is added.
/// - A vertical gap wider than 0.75 of the line height starts a new paragraph, separated by "\n", and so
///   does going back up to the top of the next column.
/// - Blank lines are dropped and every line is trimmed.
public enum OCRTextAssembly {
    /// Fraction of the line height a vertical gap must exceed to start a new paragraph.
    public static let paragraphGap: CGFloat = 0.75

    public static func readingOrder(_ lines: [OCRLine]) -> [OCRLine] {
        let kept = lines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        let columns = columns(kept)
        guard columns.count > 1 else { return rowOrder(kept) }
        return columns.flatMap(readingOrder)
    }

    /// Splits at every empty vertical strip; returns one group when that does not give columns that
    /// each hold more than one row.
    private static func columns(_ lines: [OCRLine]) -> [[OCRLine]] {
        let byLeft = lines.enumerated().sorted { lhs, rhs in
            if lhs.element.box.minX != rhs.element.box.minX { return lhs.element.box.minX < rhs.element.box.minX }
            return lhs.offset < rhs.offset
        }.map(\.element)
        var groups: [[OCRLine]] = []
        var right = -CGFloat.infinity
        for line in byLeft {
            if line.box.minX > right {
                groups.append([line])
            } else {
                groups[groups.count - 1].append(line)
            }
            right = max(right, line.box.maxX)
        }
        let allColumns = groups.allSatisfy { group in group.contains { !sameRow(group[0], $0) } }
        return groups.count > 1 && allColumns ? groups : [lines]
    }

    private static func rowOrder(_ kept: [OCRLine]) -> [OCRLine] {
        // Vision's order is the tie-breaker, so equal boxes keep it.
        let byTop = kept.enumerated().sorted { lhs, rhs in
            if lhs.element.box.maxY != rhs.element.box.maxY { return lhs.element.box.maxY > rhs.element.box.maxY }
            return lhs.offset < rhs.offset
        }.map(\.element)

        var rows: [[OCRLine]] = []
        for line in byTop {
            if let last = rows.last?.first, sameRow(last, line) {
                rows[rows.count - 1].append(line)
            } else {
                rows.append([line])
            }
        }
        return rows.flatMap { row in row.sorted { $0.box.minX < $1.box.minX } }
    }

    /// Joins lines already in reading order.
    public static func assemble(_ lines: [OCRLine]) -> String {
        var text = ""
        var previous: OCRLine?
        for line in lines {
            let current = line.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !current.isEmpty else { continue }
            defer { previous = line }
            guard let previous else {
                text = current
                continue
            }
            if startsParagraph(after: previous, line) {
                text += "\n" + current
            } else if text.hasSuffix("-"), text.dropLast().last?.isLetter == true {
                text += current
            } else if let last = text.last, let first = current.first, isUnspaced(last), isUnspaced(first) {
                text += current
            } else {
                text += " " + current
            }
        }
        return text
    }

    private static func sameRow(_ a: OCRLine, _ b: OCRLine) -> Bool {
        let overlap = min(a.box.maxY, b.box.maxY) - max(a.box.minY, b.box.minY)
        return overlap >= 0.5 * min(a.box.height, b.box.height)
    }

    /// A new paragraph when the next line sits lower than the previous one by a gap wider than
    /// `paragraphGap` of the line height, or when it sits above it (the top of the next column). Lines
    /// on the same row never break.
    private static func startsParagraph(after previous: OCRLine, _ line: OCRLine) -> Bool {
        guard !sameRow(previous, line) else { return false }
        if line.box.minY > previous.box.maxY { return true } // back up: the next column
        let gap = previous.box.minY - line.box.maxY
        let height = min(previous.box.height, line.box.height)
        return gap > paragraphGap * height
    }

    private static func isUnspaced(_ character: Character) -> Bool {
        character.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3040...0x30FF, // Hiragana, Katakana
                 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xF900...0xFAFF, // Han
                 0x3000...0x303F, 0xFF00...0xFFEF: // CJK punctuation, full-width forms
                true
            default:
                false
            }
        }
    }
}
