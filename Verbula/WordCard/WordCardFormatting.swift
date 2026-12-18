import Foundation
import Lexicon
import Study
import SwiftUI

/// P2's texts that depend on values: the class next to the lemma (criterion 5) and the saved line
/// of `p2-salva` ("No vocabulário desde 9 dez · 2 contextos").
enum WordCardFormatting {
    /// Criterion 5: the class in Portuguese.
    static func name(of partOfSpeech: PartOfSpeech) -> String {
        switch partOfSpeech {
        case .noun: String(localized: "substantivo")
        case .verb: String(localized: "verbo")
        case .adjective: String(localized: "adjetivo")
        case .adverb: String(localized: "advérbio")
        case .pronoun: String(localized: "pronome")
        case .preposition: String(localized: "preposição")
        case .conjunction: String(localized: "conjunção")
        case .interjection: String(localized: "interjeição")
        case .determiner: String(localized: "determinante")
        case .numeral: String(localized: "numeral")
        }
    }

    /// "No vocabulário desde 9 dez · 1 contexto" (criterion 8) / "· 2 contextos" (criterion 20).
    static func savedLine(_ word: SavedWord, locale: Locale = LanguageNames.interfaceLocale) -> String {
        let count = word.contextCount == 1
            ? String(localized: "1 contexto")
            : String(localized: "\(word.contextCount) contextos")
        return String(localized: "No vocabulário desde \(dayMonth(word.createdAt, locale: locale)) · \(count)")
    }

    /// "9 dez": the day and the short month name without its period.
    static func dayMonth(_ date: Date, locale: Locale) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        let parts = calendar.dateComponents([.day, .month], from: date)
        let formatter = DateFormatter()
        formatter.locale = locale
        guard let day = parts.day, let month = parts.month,
              let symbols = formatter.shortStandaloneMonthSymbols, symbols.indices.contains(month - 1)
        else { return date.formatted(date: .abbreviated, time: .omitted) }
        let name = symbols[month - 1].replacingOccurrences(of: ".", with: "").lowercased(with: locale)
        return "\(day) \(name)"
    }
}

extension Color {
    /// The saved state of `p2-salva`: `#1d7a34` on `--green-tint` (#e4f5e8); in dark mode the
    /// system green on a 15 % tint.
    static let savedGreen = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .systemGreen
            : NSColor(srgbRed: 0x1D / 255, green: 0x7A / 255, blue: 0x34 / 255, alpha: 1)
    })
    static let savedGreenTint = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor.systemGreen.withAlphaComponent(0.15)
            : NSColor(srgbRed: 0xE4 / 255, green: 0xF5 / 255, blue: 0xE8 / 255, alpha: 1)
    })
}
