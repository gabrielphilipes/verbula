import Capabilities
import Foundation

/// The onboarding steps: O6 only when `FirstTranslation` has a sentence for the study language
/// and its translation is available (criterion 46, AD-069); otherwise O5 is the last one (AD-012).
public enum OnboardingStep: Int, CaseIterable, Sendable {
    /// O1 · Boas-vindas.
    case welcome
    /// O2 · Idiomas.
    case languages
    /// O3 · Recursos do par.
    case features
    /// O4 · Atalhos.
    case shortcuts
    /// O5 · Barra de menus ("Concluir" when there is no O6).
    case menuBar
    /// O6 · Sua primeira tradução (criteria 45-52).
    case firstTranslation
}

/// Navigation and the O2 choices (criteria 5, 8, 9, 12): which step shows, whether "Voltar" and
/// "Continuar" are enabled, and the native/study tags (canonical, `LanguageTag`) chosen so far.
/// What "Continuar" does on each step (saving the pair, finishing) is the app's.
public struct OnboardingFlow: Sendable, Equatable {
    public private(set) var step: OnboardingStep = .welcome
    /// `nil` shows "Escolha…".
    public private(set) var nativeTag: String?
    /// `nil` shows "Escolha…".
    public private(set) var studyTag: String?
    /// The pair's translation as O3 read it, for the native and study it was read with (Q15).
    private var translationRead: TranslationRead?

    private struct TranslationRead: Sendable, Equatable {
        let native: String
        let study: String
        let state: FeatureState
    }

    /// - Parameters:
    ///   - nativeTag: the system language's entry, or `nil` when it is not in the catalog (criterion 8).
    ///   - studyTag: `nil` on the first run (criterion 5, Q8).
    public init(nativeTag: String?, studyTag: String? = nil) {
        self.nativeTag = nativeTag
        self.studyTag = studyTag == nativeTag ? nil : studyTag
    }

    /// Criterion 46: O6 is a step while the chosen study language has a sentence and the pair's
    /// translation is not read as anything but "Disponível" in O3. Before the choice, the study
    /// pre-selected in O2 decides (none on the first run).
    public var hasFirstTranslation: Bool {
        let translation = translationRead.flatMap { read in
            read.native == nativeTag && read.study == studyTag ? read.state : nil
        }
        return FirstTranslation.isShown(studyTag: studyTag, translation: translation)
    }

    /// The step dots: 6 with O6, 5 without (criterion 46).
    public var stepCount: Int {
        hasFirstTranslation ? OnboardingStep.allCases.count : OnboardingStep.allCases.count - 1
    }

    /// Criterion 1: disabled on O1.
    public var canGoBack: Bool { step != .welcome }

    /// Criteria 5 and 8: O2 needs both languages.
    public var canContinue: Bool {
        step != .languages || (nativeTag != nil && studyTag != nil)
    }

    /// The last step shows "Concluir": O6, or O5 without O6 (criterion 46).
    public var isLastStep: Bool { step == (hasFirstTranslation ? .firstTranslation : .menuBar) }

    /// O3 read the translation of the pair `native` → `study` (canonical tags) as `state` (Q15).
    /// O6 dropped while it is on screen sends the flow back to O5.
    public mutating func translationRead(_ state: FeatureState, native: String, study: String) {
        translationRead = TranslationRead(native: native, study: study, state: state)
        if step == .firstTranslation, !hasFirstTranslation { step = .menuBar }
    }

    /// Criterion 9: choosing the study language as native sends the study back to "Escolha…".
    public mutating func chooseNative(_ tag: String?) {
        nativeTag = tag
        if studyTag == tag { studyTag = nil }
    }

    public mutating func chooseStudy(_ tag: String?) {
        studyTag = tag == nativeTag ? nil : tag
    }

    /// The study options for the current native came back without the chosen study (criterion 7).
    public mutating func keepStudy(in options: Set<String>) {
        if let studyTag, !options.contains(studyTag) { self.studyTag = nil }
    }

    /// Criterion 12: the previous step, with the choices kept.
    public mutating func back() {
        guard let previous = OnboardingStep(rawValue: step.rawValue - 1) else { return }
        step = previous
    }

    /// The next step; does nothing on the last step or while "Continuar" is disabled.
    public mutating func advance() {
        guard canContinue, !isLastStep, let next = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        step = next
    }
}
