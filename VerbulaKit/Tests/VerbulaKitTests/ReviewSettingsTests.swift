import Foundation
import Testing
@testable import Study

@Suite("ReviewSettings: door 4 keys, defaults and clamping")
final class ReviewSettingsTests {
    let name = "ReviewSettingsTests.\(UUID().uuidString)"
    let defaults: UserDefaults
    let settings: ReviewSettings

    init() {
        defaults = UserDefaults(suiteName: name)!
        settings = ReviewSettings(defaults: defaults)
    }

    deinit {
        defaults.removePersistentDomain(forName: name)
    }

    @Test func keysAreTheLiteralsOfDoor4() {
        #expect(ReviewSettings.Key.newCardsPerDay == "review.newCardsPerDay")
        #expect(ReviewSettings.Key.reviewsPerDay == "review.reviewsPerDay")
        #expect(ReviewSettings.Key.desiredRetention == "review.desiredRetention")
        #expect(ReviewSettings.Key.showsMenuBarCounter == "menuBar.showsCounter")
        #expect(ReviewSettings.Key.reminderIsOn == "reminder.isOn")
        #expect(ReviewSettings.Key.reminderMinutes == "reminder.minutes")
        #expect(ReviewSettings.Key.reminderLastScheduledFire == "reminder.lastScheduledFire")
    }

    @Test func emptyDefaultsReadTheDefaults() {
        #expect(settings.newCardsPerDay == 20)
        #expect(settings.reviewsPerDay == 200)
        #expect(settings.desiredRetention == 0.90)
        #expect(settings.showsMenuBarCounter == true)
        #expect(settings.reminderIsOn == false)
        #expect(settings.reminderMinutes == 1140)
        #expect(settings.reminderLastScheduledFire == nil)
    }

    @Test func writesAreStoredUnderTheKeys() {
        settings.newCardsPerDay = 5
        settings.reviewsPerDay = 0
        settings.desiredRetention = 0.85
        settings.showsMenuBarCounter = false
        settings.reminderIsOn = true
        settings.reminderMinutes = 480
        let fire = Date(timeIntervalSince1970: 1_800_000_000)
        settings.reminderLastScheduledFire = fire

        #expect(defaults.integer(forKey: "review.newCardsPerDay") == 5)
        #expect(defaults.integer(forKey: "review.reviewsPerDay") == 0)
        #expect(defaults.double(forKey: "review.desiredRetention") == 0.85)
        #expect(defaults.bool(forKey: "menuBar.showsCounter") == false)
        #expect(defaults.bool(forKey: "reminder.isOn") == true)
        #expect(defaults.integer(forKey: "reminder.minutes") == 480)
        #expect(defaults.object(forKey: "reminder.lastScheduledFire") as? Date == fire)

        // A second instance over the same defaults reads the same values.
        let again = ReviewSettings(defaults: defaults)
        #expect(again.newCardsPerDay == 5)
        #expect(again.reviewsPerDay == 0)
        #expect(again.desiredRetention == 0.85)
        #expect(again.reminderLastScheduledFire == fire)

        settings.reminderLastScheduledFire = nil
        #expect(defaults.object(forKey: "reminder.lastScheduledFire") == nil)
    }

    @Test func limitsClampTo0Through9999() {
        settings.newCardsPerDay = -3
        #expect(settings.newCardsPerDay == 0)
        settings.newCardsPerDay = 10_000
        #expect(settings.newCardsPerDay == 9999)
        settings.reviewsPerDay = 9999
        #expect(settings.reviewsPerDay == 9999)

        // Out-of-range values written by someone else are clamped on read.
        defaults.set(123_456, forKey: "review.reviewsPerDay")
        #expect(settings.reviewsPerDay == 9999)
        defaults.set(-1, forKey: "review.newCardsPerDay")
        #expect(settings.newCardsPerDay == 0)
    }

    @Test func retentionClampsAndMovesByWholePoints() {
        settings.desiredRetention = 0.5
        #expect(settings.desiredRetention == 0.70)
        settings.desiredRetention = 0.99
        #expect(settings.desiredRetention == 0.97)
        settings.desiredRetention = 0.876
        #expect(settings.desiredRetention == 0.88)
        defaults.set(Double.nan, forKey: "review.desiredRetention")
        #expect(settings.desiredRetention == 0.90)
        defaults.set(2.0, forKey: "review.desiredRetention")
        #expect(settings.desiredRetention == 0.97)
    }

    @Test func reminderMinutesClampToADay() {
        settings.reminderMinutes = -10
        #expect(settings.reminderMinutes == 0)
        settings.reminderMinutes = 1440
        #expect(settings.reminderMinutes == 1439)
    }

    @Test func wrongTypesReadAsDefaults() {
        defaults.set("muitos", forKey: "review.newCardsPerDay")
        defaults.set("sim", forKey: "menuBar.showsCounter")
        defaults.set("ontem", forKey: "reminder.lastScheduledFire")
        #expect(settings.newCardsPerDay == 20)
        #expect(settings.showsMenuBarCounter == true)
        #expect(settings.reminderLastScheduledFire == nil)
    }
}
