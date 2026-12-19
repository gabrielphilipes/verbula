import Capabilities
import Foundation
import SwiftData
import Testing
@testable import Translate

/// A2 rules of `StudyLanguages`: native change, "+", the native picker lock, and the review O2
/// (criteria 38-40, 51, 55).
@MainActor
@Suite("Managing study languages (criteria 38-40, 51, 55)")
struct StudyLanguagesManagementTests {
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

    func studyLanguageCount() throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<StudyLanguage>())
    }

    func recordCount() throws -> Int {
        try ModelContext(container).fetchCount(FetchDescriptor<TranslationRecord>())
    }

    /// Every pair is supported.
    static let anyPair: (String, String) async -> Bool = { _, _ in true }

    func studies(_ languages: StudyLanguages, native: String) -> [String] {
        languages.languages(native: native).map(\.studyLanguage)
    }

    // Criterion 38, its example: pt-BR with [en, es] → en with [es], active es; back → [en, es].
    @Test func changingTheNativeRecreatesThePairsAndComesBack() async throws {
        let languages = languages()
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.choose(native: "pt-BR", study: "es")
        languages.activate(english.id)

        #expect(await languages.changeNative(to: "en", pairSupported: Self.anyPair))
        #expect(studies(languages, native: "en") == ["es"])
        #expect(languages.active?.nativeLanguage == "en")
        #expect(languages.active?.studyLanguage == "es")
        // The pairs of the previous native stay unchanged.
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        #expect(try studyLanguageCount() == 3)

        #expect(await languages.changeNative(to: "pt-BR", pairSupported: Self.anyPair))
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        // The active of before the return (es) still exists: same study.
        #expect(languages.active?.id == spanish.id)
        #expect(try studyLanguageCount() == 3)
    }

    @Test func activeKeepsTheSameStudyWhenItExists() async {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.choose(native: "pt-BR", study: "fr")
        #expect(await languages.changeNative(to: "es", pairSupported: Self.anyPair))
        #expect(studies(languages, native: "es") == ["en", "fr"])
        #expect(languages.active?.studyLanguage == "fr")
    }

    @Test func unsupportedPairsAreSkipped() async {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.choose(native: "pt-BR", study: "ja")
        #expect(await languages.changeNative(to: "es") { _, study in study != "ja" })
        #expect(studies(languages, native: "es") == ["en"])
        #expect(languages.active?.studyLanguage == "en")
    }

    @Test func aChangeThatWouldEmptyTheListChangesNothing() async throws {
        let languages = languages()
        let english = languages.choose(native: "pt-BR", study: "en")
        #expect(!(await languages.changeNative(to: "en", pairSupported: Self.anyPair)))
        #expect(!(await languages.changeNative(to: "es") { _, _ in false }))
        #expect(languages.active?.id == english.id)
        #expect(try studyLanguageCount() == 1)
    }

    @Test func archivedPairOfTheNewNativeComesBack() async throws {
        let languages = languages()
        languages.choose(native: "en", study: "es")
        let french = languages.choose(native: "en", study: "fr")
        languages.archive(french.id)
        languages.choose(native: "pt-BR", study: "fr")
        #expect(await languages.changeNative(to: "en", pairSupported: Self.anyPair))
        #expect(languages.active?.id == french.id)
        #expect(studies(languages, native: "en") == ["es", "fr"])
        #expect(try studyLanguageCount() == 3)
    }

    @Test func activePairChangeIsAnnounced() async {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "es")
        var changes: [LanguagePair?] = []
        languages.onActivePairChange = { changes.append($0) }
        await languages.changeNative(to: "en", pairSupported: Self.anyPair)
        #expect(changes == [LanguagePair(native: Locale.Language(identifier: "en"), study: Locale.Language(identifier: "es"))])
    }

    // Criterion 39
    @Test func soleStudyLanguageLocksTheNativePicker() {
        let languages = languages()
        #expect(languages.soleStudyLanguage == nil)
        let english = languages.choose(native: "pt-BR", study: "en")
        #expect(languages.soleStudyLanguage == "en")
        languages.choose(native: "pt-BR", study: "es")
        #expect(languages.soleStudyLanguage == nil)
        languages.activate(english.id)
        #expect(languages.soleStudyLanguage == nil)
    }

    // Criterion 40
    @Test func addingDoesNotChangeTheActive() throws {
        let languages = languages()
        let english = languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        #expect(languages.active?.id == english.id)
        #expect(languages.languages(native: "pt-BR").map(\.id) == [english.id, spanish.id])
        #expect(!spanish.isArchived)
        #expect(try studyLanguageCount() == 2)
    }

    @Test func addingAnArchivedLanguageBringsTheSameRowBack() throws {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        let spanish = languages.add(native: "pt-BR", study: "es")
        languages.archive(spanish.id)
        #expect(studies(languages, native: "pt-BR") == ["en"])
        let back = languages.add(native: "pt-BR", study: "es")
        #expect(back.id == spanish.id)
        #expect(!back.isArchived)
        #expect(studies(languages, native: "pt-BR") == ["en", "es"])
        #expect(try studyLanguageCount() == 2)
    }

    // Criterion 51: the review O2 with a new native carries the list over (criterion 38), then
    // chooses the pair (criterion 10); the previous native's rows stay.
    @Test func reviewWithANewNativeCarriesTheListOver() async throws {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.add(native: "pt-BR", study: "es")
        let chosen = await languages.choose(native: "en", study: "fr", carryingOver: Self.anyPair)
        #expect(languages.active == chosen)
        #expect(chosen.nativeLanguage == "en" && chosen.studyLanguage == "fr")
        #expect(Set(studies(languages, native: "en")) == ["es", "fr"])
        #expect(studies(languages, native: "pt-BR") == ["en", "es"])
        #expect(try studyLanguageCount() == 4)
    }

    @Test func reviewWithTheSameNativeOnlyChooses() async throws {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.add(native: "pt-BR", study: "es")
        let chosen = await languages.choose(native: "pt-BR", study: "fr") { _, _ in
            Issue.record("no carry-over with the same native")
            return true
        }
        #expect(languages.active == chosen)
        #expect(studies(languages, native: "pt-BR") == ["en", "es", "fr"])
        #expect(try studyLanguageCount() == 3)
    }

    @Test func reviewCarryOverSkipsUnsupportedPairs() async throws {
        let languages = languages()
        languages.choose(native: "pt-BR", study: "en")
        languages.add(native: "pt-BR", study: "ja")
        await languages.choose(native: "es", study: "en") { _, study in study != "ja" }
        #expect(studies(languages, native: "es") == ["en"])
        #expect(try studyLanguageCount() == 3)
    }

    // Criterion 55: native change, archive and unarchive never lower the counts.
    @Test func countsNeverDecreaseAcrossTheA2Actions() async throws {
        HistoryStore(container: container).add(HistoryEntry(
            sourceText: "Hello", translatedText: "Olá", sourceLanguage: "en", targetLanguage: "pt-BR",
            origin: .typed, createdAt: .now
        ))
        let languages = languages()
        var counts: [(Int, Int)] = []
        func snapshot() throws { counts.append((try studyLanguageCount(), try recordCount())) }

        try snapshot()
        languages.choose(native: "pt-BR", study: "en"); try snapshot()
        let spanish = languages.add(native: "pt-BR", study: "es"); try snapshot()
        await languages.changeNative(to: "en", pairSupported: Self.anyPair); try snapshot()
        await languages.changeNative(to: "pt-BR", pairSupported: Self.anyPair); try snapshot()
        languages.archive(spanish.id); try snapshot()
        languages.add(native: "pt-BR", study: "es"); try snapshot()
        languages.choose(native: "pt-BR", study: "fr"); try snapshot() // review onboarding
        await languages.choose(native: "en", study: "de", carryingOver: Self.anyPair); try snapshot() // review, new native

        for (before, after) in zip(counts, counts.dropFirst()) {
            #expect(after.0 >= before.0)
            #expect(after.1 >= before.1)
        }
        #expect(counts.last! == (6, 1))
    }
}
