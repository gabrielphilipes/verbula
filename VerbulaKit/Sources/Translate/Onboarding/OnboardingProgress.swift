import Foundation

/// Door 3 of phase 1c (AD-056): whether the onboarding was completed, in `UserDefaults`.
@MainActor
public struct OnboardingProgress {
    /// `UserDefaults` key: `1` once the 1c onboarding is completed, `2` since phase 2b (door 3, AD-069).
    public static let completedVersionKey = "onboarding.completedVersion"
    /// The version this build's onboarding writes when it ends, in O6 or in O5 without O6 (criterion 51).
    public static let currentVersion = 2

    private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// `nil` until an onboarding was completed.
    public var completedVersion: Int? {
        defaults.object(forKey: Self.completedVersionKey) as? Int
    }

    /// The onboarding ended: "Concluir" or "Pular" on its last step (criteria 25, 51). Closing the
    /// window before it never calls this (criterion 2).
    public func markCompleted() {
        defaults.set(Self.currentVersion, forKey: Self.completedVersionKey)
    }

    /// Criteria 1 and 58: the first-run onboarding opens when it was never completed, or when there
    /// is no active study language (the store failed or was deleted). Any version counts as
    /// completed: `1` (phase 1c) never sees O6 (criterion 51, Q7).
    public func needsOnboarding(hasActiveLanguage: Bool) -> Bool {
        completedVersion == nil || !hasActiveLanguage
    }
}
