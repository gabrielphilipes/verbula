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
        #expect(OnboardingFlow.stepCount == 5)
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

    @Test func o5IsTheLastStep() {
        var flow = OnboardingFlow(nativeTag: "pt-BR", studyTag: "en")
        for _ in 0..<10 { flow.advance() }
        #expect(flow.step == .menuBar)
        #expect(flow.isLastStep)
    }
}
