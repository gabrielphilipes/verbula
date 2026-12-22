import Foundation
import Lexicon
import Study
import SwiftUI
import Translate

/// Texts of the J2 that depend on values (2b criteria 2, 6). No new String Catalog entries until
/// phase 4 (AD-045), so the singulars are spelled out instead of using plural rules.
enum VocabularyFormatting {
    /// "0 palavras", "1 palavra", "248 palavras" (2b criterion 2).
    static func count(_ count: Int) -> String {
        count == 1 ? String(localized: "1 palavra") : String(localized: "\(count) palavras")
    }

    /// "Ocorrências · 3 contextos" / "Ocorrências · 1 contexto" (2b criterion 6).
    static func occurrences(_ count: Int) -> String {
        let contexts = count == 1 ? String(localized: "1 contexto") : String(localized: "\(count) contextos")
        return String(localized: "Ocorrências · \(contexts)")
    }

    /// Title of the delete alert (2b criterion 29, AD-070): "Apagar “figure out”?".
    static func deleteTitle(_ lemma: String) -> String {
        String(localized: "Apagar “\(lemma)”?")
    }

    /// Text of the delete alert (2b criterion 29, AD-070), with the singular of the criterion.
    static func deleteMessage(contexts count: Int) -> String {
        count == 1
            ? String(localized: "A palavra e o 1 contexto dela será removido deste Mac. Não dá para desfazer.")
            : String(localized: "A palavra e os \(count) contextos dela serão removidos deste Mac. Não dá para desfazer.")
    }

    /// The dot of a review status (`.dot.new`, `.dot.due`, `.dot.learn`, `.dot.ok` of `j2-b`, 3a
    /// criterion 23): accent, red, orange and green.
    static func color(of status: ReviewStatus) -> Color {
        switch status {
        case .new: .accentColor
        case .dueToday: .red
        case .learning: .orange
        case .upToDate: .green
        }
    }

    /// The tag of the detail (2b criterion 6): the 2a names, "phrasal verb" and "expressão".
    static func name(of wordClass: VocabularyClass) -> String {
        switch wordClass {
        case .partOfSpeech(let partOfSpeech): WordCardFormatting.name(of: partOfSpeech)
        case .phrasalVerb: String(localized: "phrasal verb")
        case .expression: String(localized: "expressão")
        }
    }

    /// "15 dez · Digitado", "14 dez · Seleção em Safari", "9 dez · Captura de tela" (2b criterion 6).
    static func dateAndOrigin(_ context: VocabularyContext, locale: Locale = LanguageNames.interfaceLocale) -> String {
        let day = WordCardFormatting.dayMonth(context.createdAt, locale: locale)
        let origin: String
        switch OriginLabel(origin: context.origin, appName: context.sourceAppName) {
        case .typed: origin = String(localized: "Digitado")
        case .selection(let app?): origin = String(localized: "Seleção em \(app)")
        case .selection(nil): origin = String(localized: "Seleção")
        case .capture: origin = String(localized: "Captura de tela")
        case .writing: origin = String(localized: "Escrita")
        }
        return "\(day) · \(origin)"
    }

    /// The sentence with the form marked as `.mark` of the canvas (2b criterion 6): both parts of a
    /// split form ("figure … out"). `size` is the sentence's (13 in the edit, `j2-editar`).
    static func sentence(_ context: VocabularyContext, size: CGFloat = 13.5) -> AttributedString {
        var text = AttributedString(context.sentence)
        for range in context.formRanges {
            guard let stringRange = Range(range, in: context.sentence),
                  let lower = AttributedString.Index(stringRange.lowerBound, within: text),
                  let upper = AttributedString.Index(stringRange.upperBound, within: text)
            else { continue }
            text[lower..<upper].backgroundColor = Color.accentColor.opacity(0.14)
            text[lower..<upper].foregroundColor = Color.accentColor
            text[lower..<upper].font = .system(size: size, weight: .semibold)
        }
        return text
    }
}
