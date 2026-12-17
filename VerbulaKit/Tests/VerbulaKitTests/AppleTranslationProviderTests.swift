import Capabilities
import Foundation
import Testing
import Translation
@testable import Translate

/// Only what does not need a live `TranslationSession` (that one needs a visible view).
@MainActor
@Suite("AppleTranslationProvider (AD-009)")
struct AppleTranslationProviderTests {
    @Test func firstRequestSetsTheConfigurationForItsDirection() async {
        let provider = AppleTranslationProvider()
        #expect(provider.configuration == nil)

        let task = Task { try await provider.translate("Hello", direction: pair.fromStudy) }
        #expect(await eventually { provider.configuration != nil })
        #expect(provider.configuration?.source == english)
        #expect(provider.configuration?.target == ptBR)

        provider.cancelPending()
        _ = await task.result
    }

    @Test func sameDirectionInvalidatesNewDirectionReplaces() async {
        let provider = AppleTranslationProvider()
        let first = Task { try await provider.translate("Hello", direction: pair.fromStudy) }
        #expect(await eventually { provider.configuration != nil })
        let version = provider.configuration?.version

        let second = Task { try await provider.translate("Hello world", direction: pair.fromStudy) }
        #expect(await eventually { provider.configuration?.version != version })
        #expect(provider.configuration?.source == english)
        #expect(provider.configuration?.target == ptBR)

        let third = Task { try await provider.translate("Olá", direction: pair.fromNative) }
        #expect(await eventually { provider.configuration?.source == ptBR })
        #expect(provider.configuration?.target == english)

        provider.cancelPending()
        for task in [first, second, third] { _ = await task.result }
    }

    @Test func cancelPendingFailsEveryCallerWithCancellation() async {
        let provider = AppleTranslationProvider()
        let tasks = [
            Task { try await provider.translate("Hello", direction: pair.fromStudy) },
            Task { try await provider.translate("Olá", direction: pair.fromNative) },
        ]
        #expect(await eventually { provider.configuration?.source == ptBR })
        provider.cancelPending()
        for task in tasks {
            let result = await task.result
            #expect(throws: CancellationError.self) { try result.get() }
        }
    }

    // Criterion 17: "Baixar" asks for a run of the view's `.translationTask` in that direction.
    @Test func prepareRequestsARunAndCancelFailsIt() async {
        let provider = AppleTranslationProvider()
        let task = Task { try await provider.prepareTranslation(for: pair.fromNative) }
        #expect(await eventually { provider.configuration?.source == ptBR })
        #expect(provider.configuration?.target == english)

        provider.cancelPending()
        let result = await task.result
        #expect(throws: CancellationError.self) { try result.get() }
    }
}
