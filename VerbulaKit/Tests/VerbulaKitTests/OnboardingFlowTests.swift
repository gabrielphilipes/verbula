import Capabilities
import Foundation
import Testing
@testable import Translate

@Suite("Onboarding flow (criteria 1, 5, 8, 9, 12)")
struct OnboardingFlowTests {
    @Test func startsOnO1WithBackDisabled() {
        let flow = OnboardingFlow(nativeTag: "pt-BR")
        #expect(flow.step == .welcome)
        #expect(!flow.canGoBack)
        #expect(flow.canContinue)
        // Criterion 46: no study chosen yet on the first run, so no O6.
        #expect(flow.stepCount == 5)
    }

    // Criterion 5
    @Test func o2NeedsAStudyLanguage() {
        var flow = OnboardingFlow(nativeTag: "pt-BR")
        flow.advance()
        #expect(flow.step == .languages)
        #expect(flow.studyTag == nil)
        #expect(!flow.canContinue)
        flow.advance()
        #expect(flow.step == .languages)
        flow.chooseStudy("en")
        #expect(flow.canContinue)
        flow.advance()
        #expect(flow.step == .features)
    }

    // Criterion 8
    @Test func o2NeedsBothWhenTheSystemLanguageIsNotListed() {
        var flow = OnboardingFlow(nativeTag: nil)
        flow.advance()
        flow.chooseStudy("en")
        #expect(!flow.canContinue)
        flow.chooseNative("pt-BR")
        #expect(flow.canContinue)
    }

    // Criterion 9
    @Test func nativeEqualToTheStudyClearsTheStudy() {
        var flow = OnboardingFlow(nativeTag: "pt-BR")
        flow.chooseStudy("en")
        flow.chooseNative("es")
        #expect(flow.studyTag == "en")
        flow.chooseNative("en")
        #expect(flow.nativeTag == "en")
        #expect(flow.studyTag == nil)
    }

    @Test func studyMissingFromTheNewOptionsIsCleared() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        flow.keepStudy(in: ["en", "es"])
        #expect(flow.studyTag == "en")
        flow.keepStudy(in: ["es"])
        #expect(flow.studyTag == nil)
    }

    // Criterion 12
    @Test func backKeepsTheChoices() {
        var flow = OnboardingFlow(nativeTag: "pt-BR")
        flow.advance()
        flow.chooseStudy("en")
        flow.advance()
        flow.advance()
        #expect(flow.step == .shortcuts)
        flow.back()
        flow.back()
        #expect(flow.step == .languages)
        #expect(flow.nativeTag == "pt-BR")
        #expect(flow.studyTag == "en")
        flow.back()
        flow.back()
        #expect(flow.step == .welcome)
    }

    // Criterion 46: without a sentence, O5 is the last step ("Concluir").
    @Test func o5IsTheLastStepWithoutASentence() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "ja")
        for _ in 0..<10 { flow.advance() }
        #expect(flow.step == .menuBar)
        #expect(flow.isLastStep)
        #expect(flow.stepCount == 5)
    }
}

@Suite("O6 in the onboarding flow (criterion 46)")
struct OnboardingFirstTranslationFlowTests {
    @Test func studyWithASentenceHasSixStepsAndO5Continues() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        #expect(flow.hasFirstTranslation)
        #expect(flow.stepCount == 6)
        for _ in 0..<4 { flow.advance() }
        #expect(flow.step == .menuBar)
        #expect(!flow.isLastStep)
        flow.advance()
        #expect(flow.step == .firstTranslation)
        #expect(flow.isLastStep)
        flow.advance()
        #expect(flow.step == .firstTranslation)
        // Criterion 50: "Voltar" goes back to O5.
        flow.back()
        #expect(flow.step == .menuBar)
    }

    @Test func o1FollowsTheStudyPreselectedInO2() {
        var flow = OnboardingFlow(nativeTag: "en", studyTag: nil)
        #expect(flow.stepCount == 5)
        flow.chooseStudy("pt-PT")
        #expect(flow.stepCount == 6)
        flow.chooseStudy("ja")
        #expect(flow.stepCount == 5)
        flow.chooseStudy("es")
        #expect(flow.stepCount == 6)
        // The review starts on the active pair (1c criterion 48).
        #expect(OnboardingFlow(nativeTag: "pt-BR", studyTag: "de").stepCount == 6)
        #expect(OnboardingFlow(nativeTag: "pt-BR", studyTag: "ko").stepCount == 5)
    }

    // Q15: translation not "Disponível" in O3 drops O6.
    @Test func translationNotAvailableInO3DropsO6() {
        for state in [FeatureState.needsDownload, .unavailable, .unavailableOnThisMac] {
            var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
            flow.translationRead(state, native: "pt-BR", study: "en")
            #expect(!flow.hasFirstTranslation)
            #expect(flow.stepCount == 5)
            for _ in 0..<10 { flow.advance() }
            #expect(flow.step == .menuBar)
            #expect(flow.isLastStep)
        }
    }

    @Test func availableTranslationKeepsO6AndADownloadBringsItBack() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        flow.translationRead(.needsDownload, native: "pt-BR", study: "en")
        #expect(flow.stepCount == 5)
        flow.translationRead(.available, native: "pt-BR", study: "en")
        #expect(flow.stepCount == 6)
    }

    @Test func aReadOfAnotherPairDoesNotCount() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        flow.translationRead(.needsDownload, native: "pt-BR", study: "en")
        flow.chooseStudy("fr")
        #expect(flow.stepCount == 6)
        flow.chooseStudy("en")
        #expect(flow.stepCount == 5)
    }

    @Test func o6DroppedWhileShownGoesBackToO5() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        for _ in 0..<5 { flow.advance() }
        #expect(flow.step == .firstTranslation)
        flow.translationRead(.needsDownload, native: "pt-BR", study: "en")
        #expect(flow.step == .menuBar)
    }
}
