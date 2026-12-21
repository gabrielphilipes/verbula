import Foundation

/// The interval text of the answer buttons (J1 verso) and of "próxima em…" (J2), criterion 12, in pt-BR.
///
/// Rounding: up to 60 s exactly is "< 1 min" (FSRS "Errei" on a new card is 60 s and j1-b-verso shows "< 1 min"); from there every step rounds to the nearest value, halves away from zero (330 s = 5,5 min → "6 min"),
/// and a value that rounds up into the next unit is shown in that unit (59 min 40 s → "1 h",
/// 23 h 40 min → "1 dia", 29,6 dias → "1 mês"). The unit is chosen on the rounded value:
/// - up to 60 s (exact, not rounded) → "< 1 min" (negative and non-finite intervals too);
/// - below 60 min → "<n> min";
/// - below 24 h → "<n> h";
/// - below 30 days → "1 dia" / "<n> dias";
/// - below 365 days → months of 30 days, "<n> mês" / "<n> meses";
/// - otherwise years of 365 days, "<n> ano" / "<n> anos".
///
/// Months and years round to 1 decimal while the rounded value is below 10, with a decimal comma
/// and no ",0" ("1,5 mês", "1 mês", "9,9 meses"), and to a whole number from 10 on ("10 meses").
/// Months and years are singular below 2 ("1,5 mês", "1,1 ano"), as pt-BR reads them.
/// Days are whole calendar spans of 86 400 s; FSRS review intervals are whole days already.
public enum ReviewIntervalFormat {
    public static func string(for interval: TimeInterval) -> String {
        // Read on the exact value: 60 s → "< 1 min" (j1-b-verso), 61 s → "1 min".
        guard interval.isFinite, interval > 60 else { return "< 1 min" }

        let minutes = round(interval / 60)
        if minutes < 60 { return "\(Int(minutes)) min" }

        let hours = round(interval / 3600)
        if hours < 24 { return "\(Int(hours)) h" }

        let exactDays = interval / 86_400
        let days = round(exactDays)
        if days < 30 { return days == 1 ? "1 dia" : "\(Int(days)) dias" }

        if days < 365 {
            let months = scaled(exactDays / 30)
            // 364 days = 12,1 months; never shown as years before 365 days.
            return "\(text(months)) \(months < 2 ? "mês" : "meses")"
        }

        let years = scaled(exactDays / 365)
        return "\(text(years)) \(years < 2 ? "ano" : "anos")"
    }

    /// The interval from `now` to `date` (e.g. a card's `due`).
    public static func string(from now: Date, to date: Date) -> String {
        string(for: date.timeIntervalSince(now))
    }

    /// 1 decimal below 10, whole number from 10 on (decided on the 1-decimal value).
    private static func scaled(_ value: Double) -> Double {
        let oneDecimal = round(value * 10) / 10
        return oneDecimal < 10 ? oneDecimal : round(value)
    }

    private static func text(_ value: Double) -> String {
        let tenths = Int(round(value * 10))
        if tenths % 10 == 0 { return "\(tenths / 10)" }
        return "\(tenths / 10),\(tenths % 10)"
    }

    /// Halves away from zero (Foundation `round`).
    private static func round(_ value: Double) -> Double { value.rounded(.toNearestOrAwayFromZero) }
}
