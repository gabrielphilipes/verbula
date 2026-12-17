import Capabilities
import Foundation
import Testing

@Suite("LanguageCapabilities (criteria 16, 17)")
struct LanguageCapabilitiesTests {
    @Test func installedIsRememberedOtherStatusesAreAskedAgain() async {
        let system = FakeSystem(status: .supported)
        let capabilities = system.capabilities
        #expect(await capabilities.translationStatus(for: pair.fromStudy) == .supported)
        #expect(await capabilities.translationStatus(for: pair.fromStudy) == .supported)
        #expect(system.statusCalls == 2)

        system.status = .installed
        #expect(await capabilities.translationStatus(for: pair.fromStudy) == .installed)
        system.status = .supported
        #expect(await capabilities.translationStatus(for: pair.fromStudy) == .installed)
        #expect(system.statusCalls == 3)
        // Another direction is asked on its own.
        #expect(await capabilities.translationStatus(for: pair.fromNative) == .supported)
    }

    @Test func voiceLanguagePrefersTheExactLanguageThenTheDefaultRegion() {
        let capabilities = FakeSystem(voices: ["en-AU", "en-US", "pt-PT", "pt-BR"]).capabilities
        #expect(capabilities.voiceLanguage(for: Locale.Language(identifier: "pt-BR")) == "pt-BR")
        #expect(capabilities.voiceLanguage(for: Locale.Language(identifier: "en")) == "en-US")
        #expect(capabilities.voiceLanguage(for: Locale.Language(identifier: "en-GB")) == "en-US")
        #expect(capabilities.voiceLanguage(for: Locale.Language(identifier: "fr")) == nil)
        #expect(capabilities.hasVoice(for: Locale.Language(identifier: "en")))
        #expect(!capabilities.hasVoice(for: Locale.Language(identifier: "fr")))
    }

    @Test func anotherRegionOfTheSameLanguageStillSpeaks() {
        let capabilities = FakeSystem(voices: ["pt-PT"]).capabilities
        #expect(capabilities.voiceLanguage(for: Locale.Language(identifier: "pt-BR")) == "pt-PT")
    }

    @Test func noVoicesNoSpeech() {
        let capabilities = FakeSystem(voices: []).capabilities
        #expect(!capabilities.hasVoice(for: Locale.Language(identifier: "en")))
    }
}
