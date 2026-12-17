import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("Models not downloaded, unsupported pair and failure (criteria 17, 18)")
struct ModelAndFailureTests {
    @Test func supportedPairShowsDownloadInsteadOfTranslating() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        fixture.controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { fixture.controller.modelMissing })
        #expect(fixture.provider.calls.isEmpty)
        #expect(fixture.controller.translation == nil)
        #expect(fixture.controller.showsIndicator == false)
        #expect(fixture.controller.failed == false)
        #expect(fixture.controller.sourceText == "The rollout was delayed.")
    }

    @Test func downloadThenTranslatesTheTextInTheField() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        let controller = fixture.controller
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { controller.modelMissing })

        controller.downloadModels()
        #expect(controller.isPreparingModels)
        #expect(await eventually { fixture.provider.preparations == [pair.fromStudy] })
        controller.downloadModels() // a second click while downloading does nothing
        await settle()
        #expect(fixture.provider.preparations.count == 1)

        fixture.system.status = .installed
        fixture.provider.finishPreparation(0)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        #expect(fixture.provider.calls[0].text == "The rollout was delayed.")
        #expect(controller.isPreparingModels == false)

        fixture.provider.respond(0, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.translation == "O lançamento atrasou." })
        #expect(controller.modelMissing == false)
        #expect(controller.canCopy)
    }

    @Test func refusedDownloadKeepsTheDownloadState() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        let controller = fixture.controller
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { controller.modelMissing })
        let checks = fixture.system.statusCalls

        controller.downloadModels()
        #expect(await eventually { fixture.provider.preparations.count == 1 })
        fixture.provider.finishPreparation(0, with: .failure(FakeError()))
        #expect(await eventually { !controller.isPreparingModels && fixture.system.statusCalls > checks })
        await settle()
        #expect(controller.modelMissing)
        #expect(fixture.provider.calls.isEmpty)
    }

    @Test func unsupportedPairHidesTheTranslation() async {
        let fixture = PanelFixture(system: FakeSystem(status: .unsupported))
        fixture.controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { fixture.controller.pairUnsupported })
        #expect(fixture.controller.modelMissing == false)
        #expect(fixture.provider.calls.isEmpty)
        #expect(!fixture.controller.canCopy)
    }

    @Test func failureKeepsTheSourceAndEditingRetries() async {
        let fixture = PanelFixture()
        let controller = fixture.controller
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { fixture.provider.calls.count == 1 })
        fixture.provider.respond(0, with: .failure(FakeError()))
        #expect(await eventually { controller.failed })
        #expect(controller.translation == nil)
        #expect(controller.sourceText == "The rollout was delayed.")
        #expect(!controller.canCopy)

        controller.textChanged("The rollout was delayed again.", pasted: false)
        #expect(await eventually { fixture.clock.sleeperCount == 1 })
        fixture.clock.advance(by: .milliseconds(500))
        #expect(await eventually { fixture.provider.calls.count == 2 })
        fixture.provider.respond(1, with: .success("O lançamento atrasou de novo."))
        #expect(await eventually { controller.translation == "O lançamento atrasou de novo." })
        #expect(controller.failed == false)
    }

    @Test func closingDuringDownloadForgetsIt() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        let controller = fixture.controller
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { controller.modelMissing })
        controller.downloadModels()
        #expect(await eventually { fixture.provider.preparations.count == 1 })

        controller.reset()
        #expect(controller.isPreparingModels == false)
        #expect(controller.modelMissing == false)
        fixture.system.status = .installed
        fixture.provider.finishPreparation(0, with: .failure(CancellationError()))
        await settle()
        #expect(fixture.provider.calls.isEmpty)
    }
}
