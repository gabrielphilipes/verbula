import Foundation

/// The review status a J2 word shows (Shape, "A situação que o J2 mostra"; criteria 23–26).
///
/// Derived on every read from the card and the day (criterion 22, H4): never stored, so the J2
/// turns "Em dia" into "Vence hoje" at local midnight without a write. The case order is the
/// order of the "Revisão" filter group (criterion 26).
public enum ReviewStatus: Sendable, Equatable, Hashable, CaseIterable {
    /// No `ReviewState` (door 1): "Nova".
    case new
    /// `due` before the next local midnight, overdue included: "Vence hoje".
    case dueToday
    /// Learning or relearning, not due today: "Aprendendo".
    case learning
    /// In review, not due today: "Em dia".
    case upToDate

    /// `nil` (or a card left in `.new`) is "Nova"; then "Vence hoje" wins over the FSRS state.
    /// The daily limits do not apply here: a review past the day's limit is still "Vence hoje".
    public static func of(_ card: ReviewCard?, day: ReviewDay) -> ReviewStatus {
        guard let card, card.state != .new else { return .new }
        if day.isDueToday(card.due) { return .dueToday }
        switch card.state {
        case .learning, .relearning: return .learning
        case .review, .new: return .upToDate
        }
    }

    /// The text of the row and of the filter item (criteria 23, 26).
    public var label: String {
        switch self {
        case .new: "Nova"
        case .dueToday: "Vence hoje"
        case .learning: "Aprendendo"
        case .upToDate: "Em dia"
        }
    }

    /// "próxima em <intervalo>" (criterion 24) with the criterion 12 interval from `day.now` to
    /// `due`; `nil` for "Nova" and "Vence hoje" (Assumptions: no next date to show).
    public static func nextReview(_ card: ReviewCard?, day: ReviewDay) -> String? {
        switch of(card, day: day) {
        case .new, .dueToday: return nil
        case .learning, .upToDate:
            guard let card else { return nil }
            return "próxima em \(ReviewIntervalFormat.string(from: day.now, to: card.due))"
        }
    }

    /// The J2 detail line (criterion 24): "Aprendendo · próxima em 2 dias", or only the label.
    public static func detail(_ card: ReviewCard?, day: ReviewDay) -> String {
        let status = of(card, day: day)
        guard let next = nextReview(card, day: day) else { return status.label }
        return "\(status.label) · \(next)"
    }
}
