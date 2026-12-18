import Foundation
import Synchronization
import Testing
@testable import Capabilities

/// Criterion 14: one state per feature of the pair, from the system's answers.
@Suite("PairFeatures (criterion 14)")
struct PairFeaturesTests {
    /// Answers of the system other than `LanguageCapabilities`.
    struct Answers {
        var captureLanguages: [Locale.Language] = [english, ptBR]
        var lemmaLanguages: Set<String> = ["en", "pt", "es", "fr"]
        var modelOnThisMac = true
        var modelLanguages: Set<String> = ["en", "pt"]

        var sources: PairFeatures.Sources {
            let answers = self
            return PairFeatures.Sources(
                captureLanguages: { _ in answers.captureLanguages },
                hasLemma: { answers.lemmaLanguages.contains($0.languageCode?.identifier ?? "") },
                languageModelOnThisMac: { answers.modelOnThisMac },
                languageModelSupports: { answers.modelLanguages.contains($0.languageCode?.identifier ?? "") }
            )
        }
    }

    /// Translation status per direction (`source>target` language codes).
    static func capabilities(_ statuses: [String: PairStatus], voices: [String] = ["en-US", "pt-BR"]) -> LanguageCapabilities {
        LanguageCapabilities(
            translationStatus: { direction in
                let key = "\(direction.source.languageCode?.identifier ?? "")>\(direction.target.languageCode?.identifier ?? "")"
                return statuses[key] ?? .installed
            },
            voiceLanguages: { voices }
        )
    }

    @Test func everythingAvailable() async {
        let features = await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: Answers().sources)
        #expect(features == PairFeatures(
            translation: .available,
            capture: .available,
            captureLanguages: [english, ptBR],
            dictionaryForm: .available,
            explanations: .available,
            pronunciation: .available
        ))
    }

    @Test func translationNeedsDownloadWhenOneDirectionIsOnlySupported() async {
        let oneWay = await PairFeatures.read(
            pair: pair, capabilities: Self.capabilities(["pt>en": .supported]), sources: Answers().sources
        )
        #expect(oneWay.translation == .needsDownload)
        let otherWay = await PairFeatures.read(
            pair: pair, capabilities: Self.capabilities(["en>pt": .supported]), sources: Answers().sources
        )
        #expect(otherWay.translation == .needsDownload)
        let unsupported = await PairFeatures.read(
            pair: pair, capabilities: Self.capabilities(["en>pt": .supported, "pt>en": .unsupported]), sources: Answers().sources
        )
        #expect(unsupported.translation == .unavailable)
    }

    @Test func captureFollowsTheOCRRule() async {
        var answers = Answers()
        answers.captureLanguages = [english]
        let some = await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: answers.sources)
        #expect(some.capture == .available)
        #expect(some.captureLanguages == [english])
        answers.captureLanguages = []
        let none = await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: answers.sources)
        #expect(none.capture == .unavailable)
    }

    @Test func dictionaryFormNeedsALemmaForTheStudyLanguage() async {
        let german = LanguagePair(native: ptBR, study: Locale.Language(identifier: "de"))
        let features = await PairFeatures.read(pair: german, capabilities: Self.capabilities([:]), sources: Answers().sources)
        #expect(features.dictionaryForm == .unavailable)
        // The native language's lemma does not count.
        let japanese = LanguagePair(native: english, study: Locale.Language(identifier: "ja"))
        #expect(await PairFeatures.read(pair: japanese, capabilities: Self.capabilities([:]), sources: Answers().sources)
            .dictionaryForm == .unavailable)
    }

    @Test func explanationsNeedTheModelOnThisMacAndBothLanguages() async {
        var answers = Answers()
        answers.modelOnThisMac = false
        #expect(await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: answers.sources)
            .explanations == .unavailableOnThisMac)
        answers.modelOnThisMac = true
        answers.modelLanguages = ["en"]
        #expect(await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: answers.sources)
            .explanations == .unavailable)
        answers.modelLanguages = ["pt"]
        #expect(await PairFeatures.read(pair: pair, capabilities: Self.capabilities([:]), sources: answers.sources)
            .explanations == .unavailable)
    }

    @Test func pronunciationNeedsAVoiceForTheStudyLanguage() async {
        let none = await PairFeatures.read(
            pair: pair, capabilities: Self.capabilities([:], voices: ["pt-BR"]), sources: Answers().sources
        )
        #expect(none.pronunciation == .needsDownload)
        let otherRegion = await PairFeatures.read(
            pair: pair, capabilities: Self.capabilities([:], voices: ["en-GB"]), sources: Answers().sources
        )
        #expect(otherRegion.pronunciation == .available)
    }

    @Test func naturalLanguageTagKeepsTheChineseScript() {
        #expect(PairFeatures.Sources.nlLanguage(Locale.Language(identifier: "pt-BR")) == .portuguese)
        #expect(PairFeatures.Sources.nlLanguage(Locale.Language(identifier: "en-GB")) == .english)
        #expect(PairFeatures.Sources.nlLanguage(Locale.Language(identifier: "zh-TW")) == .traditionalChinese)
        #expect(PairFeatures.Sources.nlLanguage(Locale.Language(identifier: "zh")) == .simplifiedChinese)
    }

    /// The real `NLTagger` (sandbox of 2026-12-18): English has a lemma, German does not.
    @Test func systemLemmaForEnglishNotGerman() {
        let sources = PairFeatures.Sources.system(captureLanguages: { _ in [] })
        #expect(sources.hasLemma(english))
        #expect(!sources.hasLemma(Locale.Language(identifier: "de")))
    }
}
