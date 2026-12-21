import Foundation

/// The review settings in `UserDefaults` (door 4, AD-112). They apply to every study language.
///
/// Reads fall back to the default when the key is missing or holds a value of the wrong type,
/// and clamp what is stored to the valid range; writes clamp before storing. So a value out of
/// range never reaches the queue, the scheduler or the reminder.
/// `@unchecked Sendable`: `UserDefaults` is documented as thread-safe but not marked `Sendable` in the SDK.
public struct ReviewSettings: @unchecked Sendable {
    /// The literal keys of door 4. One-way: renaming one loses the user's setting.
    public enum Key {
        public static let newCardsPerDay = "review.newCardsPerDay"
        public static let reviewsPerDay = "review.reviewsPerDay"
        public static let desiredRetention = "review.desiredRetention"
        public static let showsMenuBarCounter = "menuBar.showsCounter"
        public static let reminderIsOn = "reminder.isOn"
        public static let reminderMinutes = "reminder.minutes"
        public static let reminderLastScheduledFire = "reminder.lastScheduledFire"
    }

    public enum Default {
        public static let newCardsPerDay = 20
        public static let reviewsPerDay = 200
        public static let desiredRetention = 0.90
        public static let showsMenuBarCounter = true
        public static let reminderIsOn = false
        /// Minutes since 0:00; 1140 = 19:00.
        public static let reminderMinutes = 1140
    }

    /// Daily limits accept whole numbers 0…9999 (criterion 31); 0 new cards = no new card enters.
    public static let limitRange = 0...9999
    /// Desired retention 70 %…97 % (criterion 30).
    public static let retentionRange = 0.70...0.97
    /// A time of day, 0:00…23:59.
    public static let minutesRange = 0...1439

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    // MARK: - A4 (Revisão)

    public var newCardsPerDay: Int {
        get { int(Key.newCardsPerDay, default: Default.newCardsPerDay, in: Self.limitRange) }
        nonmutating set { defaults.set(Self.clamp(newValue, to: Self.limitRange), forKey: Key.newCardsPerDay) }
    }

    public var reviewsPerDay: Int {
        get { int(Key.reviewsPerDay, default: Default.reviewsPerDay, in: Self.limitRange) }
        nonmutating set { defaults.set(Self.clamp(newValue, to: Self.limitRange), forKey: Key.reviewsPerDay) }
    }

    /// Clamped to 0.70…0.97 and rounded to whole percentage points (the A4 control moves 1 point at
    /// a time, criterion 32). A non-finite stored value reads as the default.
    public var desiredRetention: Double {
        get {
            guard let value = defaults.object(forKey: Key.desiredRetention) as? NSNumber,
                  value.doubleValue.isFinite
            else { return Default.desiredRetention }
            return Self.normalizedRetention(value.doubleValue)
        }
        nonmutating set {
            let value = newValue.isFinite ? Self.normalizedRetention(newValue) : Default.desiredRetention
            defaults.set(value, forKey: Key.desiredRetention)
        }
    }

    // MARK: - A1 (Geral)

    public var showsMenuBarCounter: Bool {
        get { bool(Key.showsMenuBarCounter, default: Default.showsMenuBarCounter) }
        nonmutating set { defaults.set(newValue, forKey: Key.showsMenuBarCounter) }
    }

    public var reminderIsOn: Bool {
        get { bool(Key.reminderIsOn, default: Default.reminderIsOn) }
        nonmutating set { defaults.set(newValue, forKey: Key.reminderIsOn) }
    }

    /// Minutes since local 0:00, clamped to 0…1439.
    public var reminderMinutes: Int {
        get { int(Key.reminderMinutes, default: Default.reminderMinutes, in: Self.minutesRange) }
        nonmutating set { defaults.set(Self.clamp(newValue, to: Self.minutesRange), forKey: Key.reminderMinutes) }
    }

    /// Date and time of the last reminder scheduled for its own day (criterion 40, H2); `nil` removes it.
    public var reminderLastScheduledFire: Date? {
        get { defaults.object(forKey: Key.reminderLastScheduledFire) as? Date }
        nonmutating set {
            if let newValue {
                defaults.set(newValue, forKey: Key.reminderLastScheduledFire)
            } else {
                defaults.removeObject(forKey: Key.reminderLastScheduledFire)
            }
        }
    }

    /// What an A4 limit field holds when it is left (criterion 31): a whole number 0…9999, spaces
    /// around it ignored; `nil` for anything else, so the field shows the last valid value again.
    public static func limit(from text: String) -> Int? {
        guard let number = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              limitRange.contains(number)
        else { return nil }
        return number
    }

    // MARK: - Helpers

    static func clamp<T: Comparable>(_ value: T, to range: ClosedRange<T>) -> T {
        min(max(value, range.lowerBound), range.upperBound)
    }

    static func normalizedRetention(_ value: Double) -> Double {
        let points = (clamp(value, to: retentionRange) * 100).rounded()
        return points / 100
    }

    private func int(_ key: String, default fallback: Int, in range: ClosedRange<Int>) -> Int {
        guard let value = defaults.object(forKey: key) as? NSNumber else { return fallback }
        let double = value.doubleValue
        guard double.isFinite else { return fallback }
        return Self.clamp(Int(Self.clamp(double, to: -1e9...1e9)), to: range)
    }

    private func bool(_ key: String, default fallback: Bool) -> Bool {
        guard let value = defaults.object(forKey: key) as? NSNumber else { return fallback }
        return value.boolValue
    }
}
