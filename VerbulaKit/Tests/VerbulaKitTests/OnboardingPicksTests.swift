import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Translate

/// Review F2 of phase 1c: on the first run, "Voltar" to O2 and another study language leaves only
/// the last pick. What the onboarding created and replaced is archived, never deleted ("Perder
/// dados"); what existed before is left as it was.
@MainActor
@Suite("First-run O2 picks (review F2)")
struct OnboardingPicksTests {
    let container: ModelContainer
    let store = TestDefaults()
    let ticks = StudyLanguagesTests.Ticks()

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
    }

    func languages() -> StudyLanguages {
        let ticks = ticks
        return StudyLanguages(container: container, defaults: store.defaults) {
            ticks.seconds += 1
            return Date(timeIntervalSince1970: 1_800_000_000 + ticks.seconds)
        }
    }

    func rows() throws -> [StudyLanguage] {
        try ModelContext(container).fetch(FetchDescriptor<StudyLanguage>(sortBy: [SortDescriptor(\.createdAt)]))
    }

    /// The reviewer's probe: es → Voltar → en.
    @Test func backAndAnotherStudyLanguageKeepsOnlyTheLastPick() throws {
        let languages = languages()
        var picks = OnboardingPicks()
        languages.choose(native: "pt-BR", study: "es", picks: &picks)
        let en = languages.choose(native: "pt-BR", study: "en", picks: &picks)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["en"])
        #expect(languages.active == en)
        let stored = try rows()
        #expect(stored.count == 2)
        #expect(stored.first { $0.studyLanguage == "es" }?.archivedAt != nil)
        #expect(stored.first { $0.studyLanguage == "en" }?.archivedAt == nil)
    }

    @Test func theSamePickTwiceKeepsIt() throws {
        let languages = languages()
        var picks = OnboardingPicks()
        let first = languages.choose(native: "pt-BR", study: "es", picks: &picks)
        let again = languages.choose(native: "pt-BR", study: "es", picks: &picks)
        #expect(first.id == again.id)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["es"])
    }

    @Test func goingBackToAnEarlierPickArchivesTheOthers() throws {
        let languages = languages()
        var picks = OnboardingPicks()
        languages.choose(native: "pt-BR", study: "es", picks: &picks)
        languages.choose(native: "pt-BR", study: "en", picks: &picks)
        languages.choose(native: "pt-BR", study: "es", picks: &picks)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["es"])
        languages.choose(native: "en", study: "fr", picks: &picks)
        #expect(languages.entries.filter { !$0.isArchived }.map(\.studyLanguage) == ["fr"])
        #expect(try rows().count == 3)
    }

    @Test func aPairThatExistedBeforeIsLeftAsItWas() throws {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.add(native: "pt-BR", study: "de")
        languages.archive(languages.languages(native: "pt-BR").first { $0.studyLanguage == "de" }!.id)
        var picks = OnboardingPicks()
        // An existing active pair, then an existing archived one, then a new one.
        languages.choose(native: "pt-BR", study: "en", picks: &picks)
        languages.choose(native: "pt-BR", study: "de", picks: &picks)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["en", "de"])
        languages.choose(native: "pt-BR", study: "es", picks: &picks)
        #expect(languages.languages(native: "pt-BR").map(\.studyLanguage) == ["en", "es"])
        #expect(languages.active?.studyLanguage == "es")
        #expect(try rows().first { $0.studyLanguage == "de" }?.archivedAt != nil)
    }
}
