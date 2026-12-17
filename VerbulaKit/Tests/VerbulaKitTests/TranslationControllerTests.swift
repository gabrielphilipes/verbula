import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("TranslationController (criteria 3-8)")
struct TranslationControllerTests {
    let provider = FakeProvider()
    let clock = TestClock()
    let controller: TranslationController

    init() {
        controller = TranslationController(
            pair: pair, provider: provider, detector: DirectionDetector(), clock: clock,
            capabilities: FakeSystem().capabilities
        )
    }

    /// Types `text` and waits until the debounce timer is armed.
    private func type(_ text: String) async {
        controller.textChanged(text, pasted: false)
        #expect(await eventually { clock.sleeperCount == 1 })
    }

    @Test func initialState() {
        #expect(controller.sourceText == "")
        #expect(controller.direction == pair.fromStudy)
        #expect(controller.detectedLanguage == nil)
        #expect(controller.translation == nil)
        #expect(controller.showsIndicator == false)
        #expect(controller.failed == false)
    }

    // Criterion 3
    @Test func translatesAfter500msWithoutTyping() async {
        await type("The rollout was delayed.")
        clock.advance(by: .milliseconds(499))
        await settle()
        #expect(provider.calls.isEmpty)

        clock.advance(by: .milliseconds(1))
        #expect(await eventually { provider.calls.count == 1 })
        await settle()
        #expect(provider.calls.count == 1)
        #expect(provider.calls[0].text == "The rollout was delayed.")
        #expect(provider.calls[0].direction == pair.fromStudy)
        #expect(controller.direction == pair.fromStudy)
        #expect(controller.detectedLanguage == english)

        provider.respond(0, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.translation == "O lançamento atrasou." })
        #expect(controller.failed == false)
    }

    // Criterion 3
    @Test func typingAgainBefore500msRestartsTheWait() async {
        await type("The rollout")
        clock.advance(by: .milliseconds(300))
        await settle()
        controller.textChanged("The rollout was", pasted: false)
        #expect(await eventually { clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(300))
        await settle()
        #expect(provider.calls.isEmpty)

        clock.advance(by: .milliseconds(200))
        #expect(await eventually { provider.calls.count == 1 })
        await settle()
        #expect(provider.calls.map(\.text) == ["The rollout was"])
    }

    // Criterion 4
    @Test func pasteTranslatesImmediately() async {
        controller.textChanged("We need to figure out why", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        #expect(provider.calls[0].text == "We need to figure out why")
    }

    // Criterion 7
    @Test func portugueseTextIsDetected() async {
        controller.textChanged("Precisamos remarcar a reunião", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        #expect(provider.calls[0].direction == pair.fromNative)
        #expect(controller.direction == pair.fromNative)
        #expect(controller.detectedLanguage == ptBR)
    }

    // Criterion 6, Must never "Stale translation"
    @Test(arguments: [false, true])
    func staleResponseIsDropped(olderAnswersLast: Bool) async {
        controller.textChanged("Hello", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        controller.textChanged("Hello world", pasted: true)
        #expect(await eventually { provider.calls.count == 2 })

        if olderAnswersLast {
            provider.respond(1, with: .success("Olá mundo"))
            #expect(await eventually { controller.translation == "Olá mundo" })
            provider.respond(0, with: .success("Olá"))
        } else {
            provider.respond(0, with: .success("Olá"))
            await settle()
            #expect(controller.translation == nil)
            provider.respond(1, with: .success("Olá mundo"))
        }
        await settle()
        #expect(controller.translation == "Olá mundo")
    }

    // Criterion 5
    @Test func indicatorOnlyAfter300msWhilePending() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 && clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(299))
        await settle()
        #expect(controller.showsIndicator == false)

        clock.advance(by: .milliseconds(1))
        #expect(await eventually { controller.showsIndicator })

        provider.respond(0, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.translation != nil })
        #expect(controller.showsIndicator == false)
    }

    // Criterion 5
    @Test func noIndicatorWhenAnswerComesBefore300ms() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 && clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(100))
        provider.respond(0, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.translation != nil })
        clock.advance(by: .milliseconds(300))
        await settle()
        #expect(controller.showsIndicator == false)
    }

    // Criterion 8
    @Test(arguments: ["", "   "])
    func clearedTextClearsAndSendsNothing(_ empty: String) async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        provider.respond(0, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.translation != nil })

        controller.textChanged(empty, pasted: false)
        #expect(controller.translation == nil)
        #expect(controller.detectedLanguage == nil)
        #expect(controller.showsIndicator == false)
        #expect(controller.failed == false)
        clock.advance(by: .seconds(1))
        await settle()
        #expect(provider.calls.count == 1)

        controller.textChanged(empty, pasted: true)
        await settle()
        #expect(provider.calls.count == 1)
    }

    // Criterion 8: clearing while a request is in flight drops its answer
    @Test func clearingDropsTheInFlightAnswer() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 && clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { controller.showsIndicator })
        controller.textChanged("", pasted: false)
        #expect(controller.showsIndicator == false)
        provider.respond(0, with: .success("O lançamento atrasou."))
        await settle()
        #expect(controller.translation == nil)
    }

    // Criterion 8: clearing before the debounce elapses sends nothing
    @Test func clearingCancelsTheDebounce() async {
        await type("The rollout")
        controller.textChanged("", pasted: false)
        clock.advance(by: .seconds(1))
        await settle()
        #expect(provider.calls.isEmpty)
    }

    @Test func failureMarksFailed() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        provider.respond(0, with: .failure(FakeError()))
        #expect(await eventually { controller.failed })
        #expect(controller.translation == nil)
        #expect(controller.showsIndicator == false)
    }

    @Test func cancellationIsIgnored() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        provider.respond(0, with: .failure(CancellationError()))
        await settle()
        #expect(controller.failed == false)
        #expect(controller.translation == nil)
    }

    @Test func resetIgnoresInFlightAndRestoresInitialState() async {
        controller.textChanged("Precisamos remarcar a reunião", pasted: true)
        #expect(await eventually { provider.calls.count == 1 && clock.sleeperCount == 1 })
        clock.advance(by: .milliseconds(300))
        #expect(await eventually { controller.showsIndicator })

        controller.reset()
        provider.respond(0, with: .success("We need to reschedule the meeting"))
        await settle()
        #expect(controller.sourceText == "")
        #expect(controller.direction == pair.fromStudy)
        #expect(controller.detectedLanguage == nil)
        #expect(controller.translation == nil)
        #expect(controller.showsIndicator == false)
        #expect(controller.failed == false)
    }

    @Test func resetCancelsTheDebounce() async {
        await type("The rollout")
        controller.reset()
        clock.advance(by: .seconds(1))
        await settle()
        #expect(provider.calls.isEmpty)
    }
}
