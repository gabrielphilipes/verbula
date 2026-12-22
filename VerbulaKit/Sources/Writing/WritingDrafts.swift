import Foundation

/// Criterion 24 (Q12-2): the tone of "Mais natural".
public enum WritingTone: String, Sendable, CaseIterable {
    case formal
    case casual
}

/// The J3 draft of each study language and the last tone, kept only on this Mac (door 2, Q6,
/// AD-141): `writing.draft.<studyLanguageID uuid lowercased>` = the text; `writing.tone` =
/// `"formal"` or `"casual"`, missing = formal. Not in SwiftData, so the full export never has them.
public struct WritingDrafts: @unchecked Sendable {
    public static let draftPrefix = "writing.draft."
    public static let toneKey = "writing.tone"

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func key(for studyLanguageID: UUID) -> String {
        draftPrefix + studyLanguageID.uuidString.lowercased()
    }

    /// Criterion 21: the last text of a study language ("" when none).
    public func draft(for studyLanguageID: UUID) -> String {
        defaults.string(forKey: Self.key(for: studyLanguageID)) ?? ""
    }

    /// Criterion 21: an empty text removes the key.
    public func save(_ text: String, for studyLanguageID: UUID) {
        if text.isEmpty {
            defaults.removeObject(forKey: Self.key(for: studyLanguageID))
        } else {
            defaults.set(text, forKey: Self.key(for: studyLanguageID))
        }
    }

    /// Criterion 24: formal until the author picks another tone.
    public var tone: WritingTone {
        get { defaults.string(forKey: Self.toneKey).flatMap(WritingTone.init(rawValue:)) ?? .formal }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.toneKey) }
    }

    /// Criterion 23: "Apagar todos os dados" removes every draft (the tone is a setting and stays).
    public func eraseAll() {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(Self.draftPrefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
