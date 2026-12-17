import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("Direction chosen by the author (criterion 11)")
struct DirectionChoiceTests {
    let fixture = PanelFixture()
    var controller: TranslationController { fixture.controller }
    var provider: FakeProvider { fixture.provider }

    @Test func choosingADirectionTranslatesNowInThatDirection() async {
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")

        controller.chooseDirection(pair.fromNative)
        #expect(controller.direction == pair.fromNative)
        #expect(controller.translation == nil) // the old one is in the other language
        #expect(await eventually { provider.calls.count == 2 })
        #expect(provider.calls[1].direction == pair.fromNative)
        #expect(provider.calls[1].text == "We need to figure out why")
    }

    @Test func detectionNeverOverridesTheChoice() async {
        await fixture.translate("Precisamos remarcar a reunião", to: "We need to reschedule the meeting")
        controller.chooseDirection(pair.fromStudy)
        #expect(await eventually { provider.calls.count == 2 })

        controller.textChanged("Precisamos remarcar a reunião de quinta", pasted: true)
        #expect(await eventually { provider.calls.count == 3 })
        #expect(provider.calls[2].direction == pair.fromStudy)
        #expect(controller.direction == pair.fromStudy)
        #expect(controller.detectedLanguage == ptBR) // "detectado" still tells what was detected
    }

    @Test func swapFlipsTheDirectionAndSticks() async {
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        controller.swapDirection()
        #expect(await eventually { provider.calls.count == 2 })
        #expect(provider.calls[1].direction == pair.fromNative)

        controller.textChanged("We need to figure out why it broke", pasted: true)
        #expect(await eventually { provider.calls.count == 3 })
        #expect(provider.calls[2].direction == pair.fromNative)

        controller.swapDirection()
        #expect(await eventually { provider.calls.count == 4 })
        #expect(provider.calls[3].direction == pair.fromStudy)
    }

    @Test func emptyFieldEndsTheChoice() async {
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        controller.chooseDirection(pair.fromNative)
        #expect(await eventually { provider.calls.count == 2 })

        controller.textChanged("", pasted: false)
        controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { provider.calls.count == 3 })
        #expect(provider.calls[2].direction == pair.fromStudy)
    }

    @Test func closingThepanelEndsTheChoice() async {
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        controller.chooseDirection(pair.fromNative)
        #expect(await eventually { provider.calls.count == 2 })

        controller.reset()
        #expect(controller.direction == pair.fromStudy)
        controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { provider.calls.count == 3 })
        #expect(provider.calls[2].direction == pair.fromStudy)
    }

    @Test func choosingWhileTypingTranslatesOnceWithoutWaiting() async {
        controller.textChanged("The rollout", pasted: false)
        #expect(await eventually { fixture.clock.sleeperCount == 1 })

        controller.chooseDirection(pair.fromNative)
        #expect(await eventually { provider.calls.count == 1 })
        fixture.clock.advance(by: .seconds(1))
        await settle()
        #expect(provider.calls.count == 1)
        #expect(provider.calls[0].direction == pair.fromNative)
    }

    @Test func choosingWithAnEmptyFieldSendsNothing() async {
        controller.chooseDirection(pair.fromNative)
        #expect(controller.direction == pair.fromNative)
        await settle()
        #expect(provider.calls.isEmpty)

        controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        #expect(provider.calls[0].direction == pair.fromNative)
    }

    @Test func choosingTheCurrentDirectionKeepsTheTranslation() async {
        await fixture.translate("We need to figure out why", to: "Precisamos descobrir por quê")
        controller.chooseDirection(pair.fromStudy)
        await settle()
        #expect(provider.calls.count == 1)
        #expect(controller.translation == "Precisamos descobrir por quê")
    }

    @Test func answerForTheOldDirectionIsDropped() async {
        controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        controller.swapDirection() // direction changed with a translation in progress (criterion 38)
        #expect(await eventually { provider.calls.count == 2 })

        provider.respond(0, with: .success("Precisamos descobrir por quê"))
        await settle()
        #expect(controller.translation == nil)
        provider.respond(1, with: .success("We need to figure out why"))
        #expect(await eventually { controller.translation == "We need to figure out why" })
    }
}
