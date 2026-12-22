import AppKit
import Capabilities
import Foundation
import Lexicon
import Study
import SwiftUI
import Translate

/// Texts of the J1 that depend on values (phase 3a criteria 3, 5, 11, 17, 44). No new String Catalog
/// entries until phase 4 (AD-045), so the singulars are spelled out, as in `VocabularyFormatting`.
enum ReviewFormatting {
    /// "Terça, 17 dez": the weekday without "-feira", the day and the short month (j1-b-inicio).
    static func today(_ date: Date, calendar: Calendar, locale: Locale = LanguageNames.interfaceLocale) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = "EEEE"
        var weekday = formatter.string(from: date)
        if let range = weekday.range(of: "-feira") { weekday.removeSubrange(range) }
        if let first = weekday.first { weekday = String(first).uppercased(with: locale) + weekday.dropFirst() }
        return "\(weekday), \(WordCardFormatting.dayMonth(date, locale: locale))"
    }

    /// "12 cards para hoje" / "1 card para hoje" (criterion 3).
    static func cardsForToday(_ count: Int) -> String {
        count == 1 ? String(localized: "1 card para hoje") : String(localized: "\(count) cards para hoje")
    }

    /// "e mais 9" under the next cards (criterion 3).
    static func andMore(_ count: Int) -> String {
        String(localized: "e mais \(count)")
    }

    /// "~5" of "minutos" (Assumptions: cards × 25 s, rounded up).
    static func minutes(_ count: Int) -> String {
        "~\(count)"
    }

    /// "Revisão · Inglês", the focus title (criterion 5).
    static func focusTitle(_ pair: LanguagePair) -> String {
        String(localized: "Revisão · \(LanguageNames.capitalized(pair.study))")
    }

    /// "7 de 12" (criterion 5).
    static func progress(_ index: Int, of total: Int) -> String {
        String(localized: "\(index) de \(total)")
    }

    /// "Seleção em Safari · 14 dez", the origin then the day, under the front's sentence (criterion 5).
    static func originAndDate(_ context: VocabularyContext, locale: Locale = LanguageNames.interfaceLocale) -> String {
        let day = WordCardFormatting.dayMonth(context.createdAt, locale: locale)
        let origin: String
        switch OriginLabel(origin: context.origin, appName: context.sourceAppName) {
        case .typed: origin = String(localized: "Digitado")
        case .selection(let app?): origin = String(localized: "Seleção em \(app)")
        case .selection(nil): origin = String(localized: "Seleção")
        case .capture: origin = String(localized: "Captura de tela")
        case .writing: origin = String(localized: "Escrita")
        }
        return "\(origin) · \(day)"
    }

    /// The name of an answer (criterion 11).
    static func name(of rating: ReviewRating) -> String {
        switch rating {
        case .again: String(localized: "Errei")
        case .hard: String(localized: "Difícil")
        case .good: String(localized: "Bom")
        case .easy: String(localized: "Fácil")
        }
    }

    /// "12 cards revisados" / "1 card revisado" (criterion 17).
    static func reviewed(_ count: Int) -> String {
        count == 1 ? String(localized: "1 card revisado") : String(localized: "\(count) cards revisados")
    }

    /// "Amanhã vencem 9 cards" / "Amanhã vence 1 card" (criteria 17, 44).
    static func dueTomorrow(_ count: Int) -> String {
        count == 1 ? String(localized: "Amanhã vence 1 card") : String(localized: "Amanhã vencem \(count) cards")
    }

    /// "83% de acerto · 5 min · Amanhã vencem 9 cards" (criterion 17); without the accuracy when no
    /// answer was saved.
    static func summaryLine(_ summary: ReviewSessionSummary) -> String {
        var parts: [String] = []
        if let accuracy = summary.accuracyPercent { parts.append(String(localized: "\(accuracy)% de acerto")) }
        parts.append(String(localized: "\(summary.minutes) min"))
        parts.append(dueTomorrow(summary.tomorrowDueCount))
        return parts.joined(separator: " · ")
    }

    /// "Revisar os 2 que errei" / "Revisar o 1 que errei" (criterion 17).
    static func reviewMissed(_ count: Int) -> String {
        count == 1 ? String(localized: "Revisar o 1 que errei") : String(localized: "Revisar os \(count) que errei")
    }

    /// "Amanhã vencem 9 cards. Você revisou em 5 dos últimos 7 dias." (criterion 44).
    static func upToDate(tomorrow: Int, completedDays: Int) -> String {
        String(localized: "\(dueTomorrow(tomorrow)). Você revisou em \(completedDays) dos últimos 7 dias.")
    }

    /// The dot of a status (`.dot.new`, `.dot.due`, `.dot.learn`, `.dot.ok` of the canvas).
    static func dotColor(_ status: ReviewStatus) -> Color {
        switch status {
        case .new: Color.accentColor
        case .dueToday: Color(nsColor: .systemRed)
        case .learning: Color(nsColor: .systemOrange)
        case .upToDate: Color(nsColor: .systemGreen)
        }
    }

    /// The sentence of the front with the form marked as `.focus-card .sent em`: both parts of a
    /// split form, in the accent colour on its tint (criterion 5).
    static func sentence(_ context: VocabularyContext) -> AttributedString {
        var text = AttributedString(context.sentence)
        for range in context.formRanges {
            guard let stringRange = Range(range, in: context.sentence),
                  let lower = AttributedString.Index(stringRange.lowerBound, within: text),
                  let upper = AttributedString.Index(stringRange.upperBound, within: text)
            else { continue }
            text[lower..<upper].backgroundColor = Color.accentColor.opacity(0.12)
            text[lower..<upper].foregroundColor = Color.accentColor
        }
        return text
    }
}

extension Color {
    /// `--bg-content` (#F5F5F7) behind the J1's cards; the window background in dark mode.
    static let reviewContent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? .windowBackgroundColor
            : NSColor(srgbRed: 0xF5 / 255, green: 0xF5 / 255, blue: 0xF7 / 255, alpha: 1)
    })
    /// `--bg-window`, the cards themselves.
    static let reviewCard = Color(nsColor: .textBackgroundColor)
}
