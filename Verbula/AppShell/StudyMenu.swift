import Capabilities
import Foundation
import Translate

/// What the P0 study-language submenu and the main window's language menu list (criteria 30, 32):
/// the not archived study languages of the active native, in the order they were added (AD-073),
/// and the active one.
struct StudyMenu: Equatable {
    struct Language: Equatable, Identifiable {
        let id: StudyLanguageEntry.ID
        /// "Inglês", "Português (Portugal)".
        let name: String
    }

    let languages: [Language]
    let activeID: StudyLanguageEntry.ID

    /// "Inglês" in "Idioma de estudo: Inglês".
    var activeName: String {
        languages.first { $0.id == activeID }?.name ?? ""
    }

    /// `nil` while there is no active study language.
    @MainActor init?(_ studyLanguages: StudyLanguages) {
        guard let active = studyLanguages.active else { return nil }
        activeID = active.id
        languages = studyLanguages.languages(native: active.nativeLanguage).map {
            Language(id: $0.id, name: LanguageNames.name(tag: $0.studyLanguage))
        }
    }
}
