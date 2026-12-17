import Capabilities
import Foundation

/// Translates one text in one direction. The MVP has only the Apple implementation (PRD, Módulos).
@MainActor
public protocol TranslationProvider: AnyObject {
    func translate(_ text: String, direction: TranslationDirection) async throws -> String
}

/// Picks the direction of a text, choosing only between the two languages of the pair (F2.3).
public protocol DirectionDetecting: Sendable {
    /// `nil` for empty or whitespace-only text.
    func direction(for text: String, in pair: LanguagePair) -> TranslationDirection?
}
