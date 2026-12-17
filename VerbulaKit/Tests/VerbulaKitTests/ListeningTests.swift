import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("Ouvir tradução and the source speaker (criteria 15, 16)")
struct ListeningTests {
    @Test func englishToPortugueseSpeaksThePortugueseTranslation() async {
        let fixture = PanelFixture()
        fixture.controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil) // no translation yet: disabled

        fixture.provider.respond(0, with: .success("Precisamos descobrir por quê"))
        #expect(await eventually { fixture.controller.translation != nil })
        #expect(fixture.controller.translationSpeech == SpeechRequest(text: "Precisamos descobrir por quê", voiceLanguage: "pt-BR"))
        #expect(fixture.controller.sourceSpeech == SpeechRequest(text: "We need to figure out why", voiceLanguage: "en-US"))
    }

    @Test func portugueseToEnglishSpeaksTheEnglishTranslation() async {
        let fixture = PanelFixture()
        fixture.controller.textChanged("Precisamos remarcar a reunião", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil) // no translation yet: disabled

        fixture.provider.respond(0, with: .success("We need to reschedule the meeting"))
        #expect(await eventually { fixture.controller.translation != nil })
        #expect(fixture.controller.translationSpeech == SpeechRequest(text: "We need to reschedule the meeting", voiceLanguage: "en-US"))
        #expect(fixture.controller.sourceSpeech == SpeechRequest(text: "Precisamos remarcar a reunião", voiceLanguage: "pt-BR"))
    }

    @Test func emptyFieldDisablesTheButton() {
        let fixture = PanelFixture()
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil)
        #expect(fixture.controller.sourceSpeech == nil)
    }

    @Test func editedTextDisablesTheButtonUntilItsTranslationArrives() async {
        let fixture = PanelFixture()
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        #expect(fixture.controller.translationSpeech != nil)

        fixture.controller.textChanged("We need to figure out how", pasted: false)
        #expect(fixture.controller.translationSpeech == nil)
    }

    @Test func failedTranslationDisablesTheButton() async {
        let fixture = PanelFixture()
        fixture.controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        fixture.provider.respond(0, with: .failure(FakeError()))
        #expect(await eventually { fixture.controller.failed })
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil)
    }

    @Test func missingModelsDisableTheButton() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        fixture.controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { fixture.controller.modelMissing })
        #expect(fixture.controller.translationSpeech == nil)
    }

    @Test func noPortugueseVoiceHidesTheButtonForEnglishToPortuguese() async {
        let fixture = PanelFixture(system: FakeSystem(voices: ["en-US"]))
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        #expect(!fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil)
        #expect(fixture.controller.sourceSpeech?.text == "We need to figure out why") // source speaker stays
    }

    @Test func noEnglishVoiceHidesTheButtonForPortugueseToEnglish() async {
        let fixture = PanelFixture(system: FakeSystem(voices: ["pt-BR"]))
        await fixture.translate("Precisamos remarcar a reunião", to: "We need to reschedule the meeting")
        #expect(!fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech == nil)
        #expect(fixture.controller.sourceSpeech?.text == "Precisamos remarcar a reunião") // source speaker stays
    }

    @Test func voiceForTheTargetShowsTheButtonEvenWithoutOneForTheSource() async {
        let fixture = PanelFixture(system: FakeSystem(voices: ["en-US"]))
        await fixture.translate("Precisamos remarcar a reunião", to: "We need to reschedule the meeting")
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.translationSpeech?.text == "We need to reschedule the meeting")
        #expect(fixture.controller.sourceSpeech == nil)
    }
}
