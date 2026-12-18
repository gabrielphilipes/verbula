import Foundation

/// Door 3 of phase 1c (AD-056): whether the onboarding was completed, in `UserDefaults`.
@MainActor
public struct OnboardingProgress {
    /// `UserDefaults` key: `1` once the 1c onboarding is completed (phase 2 writes `2`, AD-069).
    public static let completedVersionKey = "onboarding.completedVersion"
    /// The version this build's onboarding writes on "Concluir"/"Pular" in O5.
    public static let currentVersion = 1

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// `nil` until an onboarding was completed.
    public var completedVersion: Int? {
        defaults.object(forKey: Self.completedVersionKey) as? Int
    }

    /// O5 "Concluir" or "Pular" (criterion 25). Closing the window before it never calls this (criterion 2).
    public func markCompleted() {
        defaults.set(Self.currentVersion, forKey: Self.completedVersionKey)
    }

    /// Criteria 1 and 58: the first-run onboarding opens when it was never completed, or when there
    /// is no active study language (the store failed or was deleted).
    public func needsOnboarding(hasActiveLanguage: Bool) -> Bool {
        completedVersion == nil || !hasActiveLanguage
    }
}
