import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("Ouvir and the source speaker (criteria 15, 16)")
struct ListeningTests {
    @Test func englishSourceSpeaksTheSource() async {
        let fixture = PanelFixture()
        fixture.controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })

        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.studySpeech == SpeechRequest(text: "We need to figure out why", voiceLanguage: "en-US"))
        #expect(fixture.controller.sourceSpeech == SpeechRequest(text: "We need to figure out why", voiceLanguage: "en-US"))
    }

    @Test func portugueseSourceSpeaksTheEnglishTranslation() async {
        let fixture = PanelFixture()
        fixture.controller.textChanged("Precisamos remarcar a reunião", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        #expect(fixture.controller.studySpeech == nil) // no English text yet

        fixture.provider.respond(0, with: .success("We need to reschedule the meeting"))
        #expect(await eventually { fixture.controller.translation != nil })
        #expect(fixture.controller.studySpeech == SpeechRequest(text: "We need to reschedule the meeting", voiceLanguage: "en-US"))
        #expect(fixture.controller.sourceSpeech == SpeechRequest(text: "Precisamos remarcar a reunião", voiceLanguage: "pt-BR"))
    }

    @Test func emptyFieldHasNothingToSpeak() {
        let fixture = PanelFixture()
        #expect(fixture.controller.studySpeech == nil)
        #expect(fixture.controller.sourceSpeech == nil)
        #expect(fixture.controller.showsListenButton)
    }

    @Test func noEnglishVoiceHidesEnglishSpeech() async {
        let fixture = PanelFixture(system: FakeSystem(voices: ["pt-BR"]))
        fixture.controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        #expect(!fixture.controller.showsListenButton)
        #expect(fixture.controller.studySpeech == nil)
        #expect(fixture.controller.sourceSpeech == nil)
    }

    @Test func noPortugueseVoiceHidesOnlyThePortugueseSpeaker() async {
        let fixture = PanelFixture(system: FakeSystem(voices: ["en-US"]))
        await fixture.translate("Precisamos remarcar a reunião", to: "We need to reschedule the meeting")
        #expect(fixture.controller.sourceSpeech == nil)
        #expect(fixture.controller.showsListenButton)
        #expect(fixture.controller.studySpeech?.text == "We need to reschedule the meeting")
    }
}
