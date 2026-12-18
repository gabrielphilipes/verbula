import Foundation

/// The onboarding steps (AD-012: five until phase 2 adds O6).
public enum OnboardingStep: Int, CaseIterable, Sendable {
    /// O1 · Boas-vindas.
    case welcome
    /// O2 · Idiomas.
    case languages
    /// O3 · Recursos do par.
    case features
    /// O4 · Atalhos.
    case shortcuts
    /// O5 · Barra de menus ("Concluir").
    case menuBar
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

    /// - Parameters:
    ///   - nativeTag: the system language's entry, or `nil` when it is not in the catalog (criterion 8).
    ///   - studyTag: `nil` on the first run (criterion 5, Q8).
    public init(nativeTag: String?, studyTag: String? = nil) {
        self.nativeTag = nativeTag
        self.studyTag = studyTag == nativeTag ? nil : studyTag
    }

    public static let stepCount = OnboardingStep.allCases.count

    /// Criterion 1: disabled on O1.
    public var canGoBack: Bool { step != .welcome }

    /// Criteria 5 and 8: O2 needs both languages.
    public var canContinue: Bool {
        step != .languages || (nativeTag != nil && studyTag != nil)
    }

    /// O5 shows "Concluir" instead of "Continuar" (AD-012).
    public var isLastStep: Bool { step == OnboardingStep.allCases.last }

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

    /// The next step; does nothing on O5 or while "Continuar" is disabled.
    public mutating func advance() {
        guard canContinue, let next = OnboardingStep(rawValue: step.rawValue + 1) else { return }
        step = next
    }
}
