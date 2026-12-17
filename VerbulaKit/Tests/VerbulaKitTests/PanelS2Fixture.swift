import Capabilities
import Foundation
@testable import Translate

/// A controller wired to fakes for the S2 criteria (11-18).
@MainActor
struct PanelFixture {
    let provider = FakeProvider()
    let clock = TestClock()
    let system: FakeSystem
    let controller: TranslationController

    init(system: FakeSystem = FakeSystem()) {
        self.system = system
        controller = TranslationController(
            pair: pair, provider: provider, detector: DirectionDetector(), clock: clock,
            capabilities: system.capabilities
        )
    }

    /// Pastes `text`, waits for the request and answers it with `translation`.
    func translate(_ text: String, to translation: String) async {
        let index = provider.calls.count
        controller.textChanged(text, pasted: true)
        _ = await eventually { provider.calls.count == index + 1 }
        provider.respond(index, with: .success(translation))
        _ = await eventually { controller.translation == translation }
    }
}
