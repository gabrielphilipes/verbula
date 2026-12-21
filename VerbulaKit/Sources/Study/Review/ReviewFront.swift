import Foundation

/// Which context (`Occurrence`) the front of a card shows (criterion 10, Q14, AD-122).
///
/// The reviews of a word are grouped in laps. A lap is the list of contexts that existed when the
/// lap's first review was answered, newest first; it lasts one review per context. The first review
/// shows the newest context, each following review the next one towards the oldest, and after the
/// oldest a new lap starts again from the newest.
///
/// - 3 contexts, reviews 1, 2, 3, 4 → contexts 1, 2, 3, 1 (1 = newest).
/// - A context saved in the middle of a lap does not change that lap; it joins the rotation on the
///   next lap, as its newest context: contexts A (newest), B, C; reviews show A, B; then D is saved;
///   the third review still shows C, the fourth starts a new lap with D, then A, B, C.
/// - A context deleted from the word leaves every lap it belonged to (the laps are rebuilt from
///   the contexts the word has now), so it is never shown; the rotation may then repeat or skip
///   one context once.
///
/// Pure: the input is the word's current contexts and the `reviewedAt` of each of its `ReviewLog`s.
public enum ReviewFront {
    public struct Context: Sendable, Equatable {
        public let id: UUID
        /// `Occurrence.createdAt`.
        public let savedAt: Date

        public init(id: UUID, savedAt: Date) {
            self.id = id
            self.savedAt = savedAt
        }
    }

    /// The context to show for the next review, or `nil` when the word has no context.
    /// - Parameters:
    ///   - contexts: the word's contexts, in any order (sorted here newest first by `savedAt`,
    ///     ties by `id` so the choice is stable).
    ///   - reviewDates: the `reviewedAt` of every `ReviewLog` of the word (any order); its count is
    ///     how many times the word has been reviewed.
    public static func context(contexts: [Context], reviewDates: [Date]) -> UUID? {
        let newestFirst = contexts.sorted {
            $0.savedAt != $1.savedAt ? $0.savedAt > $1.savedAt : $0.id.uuidString < $1.id.uuidString
        }
        guard !newestFirst.isEmpty else { return nil }

        var lap: [Context] = []
        var position = 0
        for reviewedAt in reviewDates.sorted() {
            if position >= lap.count {
                lap = snapshot(newestFirst, at: reviewedAt)
                position = 0
            }
            position += 1
        }
        if position >= lap.count {
            return newestFirst[0].id  // a new lap starts with every context there is now
        }
        return lap[position].id
    }

    /// The contexts saved by `moment`, newest first. A review older than every context (clock
    /// change) uses all the contexts, so a lap is never empty.
    private static func snapshot(_ newestFirst: [Context], at moment: Date) -> [Context] {
        let saved = newestFirst.filter { $0.savedAt <= moment }
        return saved.isEmpty ? newestFirst : saved
    }
}
