import Capabilities
import Foundation
import Testing
@testable import Translate

@MainActor
@Suite("Copiar tradução and ⌘↩ (criterion 12)")
struct CopyingTests {
    let fixture = PanelFixture()
    let pasteboard = FakePasteboard()
    var controller: TranslationController { fixture.controller }
    var provider: FakeProvider { fixture.provider }

    @Test func copiesTheTranslationOfTheCurrentText() async {
        await fixture.translate("The rollout was delayed.", to: "O lançamento atrasou.")
        #expect(controller.canCopy)
        #expect(controller.copyTranslation(to: pasteboard))
        #expect(pasteboard.written == ["O lançamento atrasou."])
    }

    @Test func nothingToCopyWhileEmptyOrTranslating() async {
        #expect(!controller.canCopy)
        #expect(!controller.copyTranslation(to: pasteboard))

        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        #expect(!controller.copyTranslation(to: pasteboard))
        #expect(pasteboard.written.isEmpty)
    }

    @Test func editedTextCannotCopyTheOldTranslation() async {
        await fixture.translate("The rollout", to: "O lançamento")
        controller.textChanged("The rollout was delayed.", pasted: false)
        #expect(controller.translation == "O lançamento") // still on screen while typing
        #expect(!controller.canCopy)
        #expect(!controller.copyTranslation(to: pasteboard))

        #expect(await eventually { fixture.clock.sleeperCount == 1 })
        fixture.clock.advance(by: .milliseconds(500))
        #expect(await eventually { provider.calls.count == 2 })
        provider.respond(1, with: .success("O lançamento atrasou."))
        #expect(await eventually { controller.canCopy })
        controller.copyTranslation(to: pasteboard)
        #expect(pasteboard.written == ["O lançamento atrasou."])
    }

    @Test func failedTranslationCannotBeCopied() async {
        controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { provider.calls.count == 1 })
        provider.respond(0, with: .failure(FakeError()))
        #expect(await eventually { controller.failed })
        #expect(!controller.canCopy)
    }

    @Test func missingModelsCannotBeCopied() async {
        let fixture = PanelFixture(system: FakeSystem(status: .supported))
        fixture.controller.textChanged("The rollout was delayed.", pasted: true)
        #expect(await eventually { fixture.controller.modelMissing })
        #expect(!fixture.controller.canCopy)
    }
}
