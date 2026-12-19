import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Translate

/// A throwaway `UserDefaults` domain per test.
final class TestDefaults {
    let name = "VerbulaKitTests-\(UUID().uuidString)"
    let defaults: UserDefaults

    init() {
        defaults = UserDefaults(suiteName: name)!
    }

    deinit {
        defaults.removePersistentDomain(forName: name)
    }
}

@MainActor
@Suite("Study languages (criteria 10, 55, 58)")
struct StudyLanguagesTests {
    let container: ModelContainer
    let store: TestDefaults
    /// One clock for every instance, so rows made by different instances never tie on `createdAt`.
    let ticks = Ticks()

    final class Ticks {
        var seconds = 0.0
    }

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        store = TestDefaults()
    }

    func languages() -> StudyLanguages {
        let ticks = ticks
        return StudyLanguages(container: container, defaults: store.defaults) {
            ticks.seconds += 1
            return Date(timeIntervalSince1970: 1_800_000_000 + ticks.seconds)
        }
    }

    func studyLanguageCount() throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<StudyLanguage>())
    }

    // Criterion 10
    @Test func newPairCreatesOneActiveRow() throws {
        let languages = languages()
        let entry = languages.choose(native: "pt-BR", study: "en")
        #expect(try studyLanguageCount() == 1)
        #expect(languages.active == entry)
        #expect(entry.nativeLanguage == "pt-BR" && entry.studyLanguage == "en")
        #expect(store.defaults.string(forKey: StudyLanguages.activeIDKey) == entry.id.uuidString)
        #expect(languages.activePair == LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en")))
    }

    @Test func samePairTwiceCreatesNothing() throws {
        let languages = languages()
        let first = languages.choose(native: "pt-BR", study: "en")
        languages.choose(native: "pt-BR", study: "es")
        let again = languages.choose(native: "pt-BR", study: "en")
        #expect(again.id == first.id)
        #expect(try studyLanguageCount() == 2)
        #expect(languages.active?.id == first.id)
    }

    @Test func archivedPairComesBackWithoutArchivedAt() throws {
        let languages = languages()
        let english = languages.choose(native: "pt-BR", study: "en")
        languages.choose(native: "pt-BR", study: "es")
        #expect(languages.archive(english.id))
        #expect(languages.entries.first { $0.id == english.id }?.isArchived == true)
        let back = languages.choose(native: "pt-BR", study: "en")
        #expect(back.id == english.id)
        #expect(back.archivedAt == nil)
        #expect(languages.active?.id == english.id)
        #expect(try studyLanguageCount() == 2)
    }

    @Test func activePairUsesTheSystemVariant() {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "zh-Hant")
        var changes: [LanguagePair?] = []
        languages.onActivePairChange = { changes.append($0) }
        languages.systemLanguage = { tag in
            Locale.Language(identifier: ["pt-BR": "pt", "zh-Hant": "zh-TW"][tag] ?? tag)
        }
        let expected = LanguagePair(native: Locale.Language(identifier: "pt"), study: Locale.Language(identifier: "zh-TW"))
        #expect(languages.activePair == expected)
        #expect(changes == [expected])
    }

    @Test func archivingTheActiveActivatesTheFirstOfTheList() {
        let languages = languages()
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.choose(native: "pt-BR", study: "es")
        let french = languages.choose(native: "pt-BR", study: "fr")
        #expect(languages.archive(french.id))
        #expect(languages.active?.id == english.id)
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        #expect(languages.archive(english.id))
        #expect(!languages.archive(spanish.id)) // the last one stays (criterion 42)
        #expect(languages.active?.id == spanish.id)
    }

    // Criterion 55: counts never decrease (create, choose again, archive, unarchive, review onboarding).
    @Test func countsNeverDecrease() throws {
        let history = HistoryStore(container: container)
        history.add(HistoryEntry(
            sourceText: "Hello", translatedText: "Olá", sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: .typed, createdAt: .now
        ))
        func recordCount() throws -> Int { try ModelContext(container).fetchCount(FetchDescriptor<TranslationRecord>()) }

        let languages = languages()
        var counts: [(Int, Int)] = []
        func snapshot() throws { counts.append((try studyLanguageCount(), try recordCount())) }

        try snapshot()
        let english = languages.choose(native: "pt-BR", study: "en"); try snapshot()
        languages.choose(native: "pt-BR", study: "es"); try snapshot()
        languages.archive(english.id); try snapshot()
        languages.choose(native: "pt-BR", study: "en"); try snapshot() // unarchive
        languages.choose(native: "en", study: "es"); try snapshot() // review onboarding with another native
        languages.choose(native: "pt-BR", study: "en"); try snapshot() // review onboarding back
        languages.activate(english.id); try snapshot()

        for (before, after) in zip(counts, counts.dropFirst()) {
            #expect(after.0 >= before.0)
            #expect(after.1 >= before.1)
        }
        #expect(counts.last! == (3, 1))
    }

    // Criterion 58
    @Test func storedActiveIsKeptAtLaunch() {
        let english = languages().choose(native: "pt-BR", study: "en")
        languages().choose(native: "pt-BR", study: "es")
        store.defaults.set(english.id.uuidString, forKey: StudyLanguages.activeIDKey)
        let relaunched = languages()
        #expect(relaunched.resolveActive())
        #expect(relaunched.active?.id == english.id)
    }

    @Test func archivedActiveFallsBackToTheFirstOfTheSameNative() {
        let first = languages()
        let english = first.choose(native: "pt-BR", study: "en")
        let spanish = first.choose(native: "pt-BR", study: "es")
        first.choose(native: "en", study: "fr")
        first.archive(english.id)
        store.defaults.set(english.id.uuidString, forKey: StudyLanguages.activeIDKey)

        let relaunched = languages()
        #expect(relaunched.active == nil)
        #expect(relaunched.resolveActive())
        #expect(relaunched.active?.id == spanish.id)
        #expect(store.defaults.string(forKey: StudyLanguages.activeIDKey) == spanish.id.uuidString)
    }

    @Test func missingActiveIDTakesTheLanguageOfTheList() {
        let english = languages().choose(native: "pt-BR", study: "en")
        store.defaults.removeObject(forKey: StudyLanguages.activeIDKey)
        let relaunched = languages()
        #expect(relaunched.resolveActive())
        #expect(relaunched.active?.id == english.id)
    }

    @Test func emptyStoreHasNoActiveAndShowsO1() {
        store.defaults.set(UUID().uuidString, forKey: StudyLanguages.activeIDKey)
        OnboardingProgress(defaults: store.defaults).markCompleted()
        let languages = languages()
        #expect(!languages.resolveActive())
        #expect(OnboardingProgress(defaults: store.defaults).needsOnboarding(hasActiveLanguage: false))
    }
}

@MainActor
@Suite("Onboarding progress (door 3, criteria 1, 2, 58)")
struct OnboardingProgressTests {
    let store = TestDefaults()

    @Test func neverCompletedShowsTheOnboarding() {
        let progress = OnboardingProgress(defaults: store.defaults)
        #expect(progress.completedVersion == nil)
        #expect(progress.needsOnboarding(hasActiveLanguage: true))
    }

    @Test func completedWithAnActiveLanguageSkipsIt() {
        let progress = OnboardingProgress(defaults: store.defaults)
        progress.markCompleted()
        // Door 3 of 2b (criterion 51): the 2b onboarding writes 2.
        #expect(store.defaults.integer(forKey: "onboarding.completedVersion") == 2)
        #expect(!progress.needsOnboarding(hasActiveLanguage: true))
        #expect(progress.needsOnboarding(hasActiveLanguage: false))
    }

    // Criterion 51 (Q7): a 1c install (1) and a 2b one (2) never see the onboarding again.
    @Test(arguments: [1, 2])
    func versionOneOrTwoCountsAsCompleted(version: Int) {
        store.defaults.set(version, forKey: OnboardingProgress.completedVersionKey)
        let progress = OnboardingProgress(defaults: store.defaults)
        #expect(progress.completedVersion == version)
        #expect(!progress.needsOnboarding(hasActiveLanguage: true))
    }
}
