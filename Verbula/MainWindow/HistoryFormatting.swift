import Capabilities
import Foundation
import Translate

/// Text and symbols of J4 for the `HistoryList` rules (strings live in the String Catalog).
enum HistoryFormatting {
    /// Locale of the interface (only pt-BR in phase 1a), not the system's.
    static let interfaceLocale = Locale(identifier: Bundle.main.preferredLocalizations.first ?? "pt-BR")

    /// "1 tradução", "312 traduções" (plural rule in the String Catalog).
    static func count(_ count: Int) -> String {
        String(localized: "\(count) traduções")
    }

    /// "Hoje", "Ontem" or "Segunda-feira, 14 dez".
    static func title(_ day: HistoryDay, calendar: Calendar) -> String {
        switch day {
        case .today: String(localized: "Hoje")
        case .yesterday: String(localized: "Ontem")
        case .other(let date): HistoryList.weekdayAndDate(date, calendar: calendar, locale: interfaceLocale)
        }
    }

    /// "Digitado · Hoje, 09:15", "Seleção em Safari · Hoje, 10:42".
    static func originAndDate(_ entry: HistoryEntry, now: Date, calendar: Calendar) -> String {
        let day = title(HistoryList.day(of: entry.createdAt, now: now, calendar: calendar), calendar: calendar)
        let when = "\(day), \(HistoryList.time(entry.createdAt, calendar: calendar))"
        switch entry.origin {
        case .typed:
            return String(localized: "Digitado · \(when)")
        case .selection:
            if let app = entry.sourceAppName, !app.isEmpty {
                return String(localized: "Seleção em \(app) · \(when)")
            }
            return String(localized: "Seleção · \(when)")
        case .capture:
            return String(localized: "Captura da tela · \(when)")
        }
    }

    /// VoiceOver name of the origin icon.
    static func originName(_ origin: RecordOrigin) -> String {
        switch origin {
        case .typed: String(localized: "Digitado")
        case .selection: String(localized: "Seleção")
        case .capture: String(localized: "Captura da tela")
        }
    }

    /// Keyboard for typed text, as in the `j4-digitado` frame.
    static func symbol(for origin: RecordOrigin) -> String {
        switch origin {
        case .typed: "keyboard"
        case .selection: "text.alignleft"
        case .capture: "camera"
        }
    }

    /// The text of the record that is in the study language ("Ouvir" speaks English).
    static func studyText(of entry: HistoryEntry, pair: LanguagePair) -> String {
        let study = pair.study.languageCode?.identifier
        return Locale.Language(identifier: entry.sourceLanguage).languageCode?.identifier == study
            ? entry.sourceText
            : entry.translatedText
    }
}
