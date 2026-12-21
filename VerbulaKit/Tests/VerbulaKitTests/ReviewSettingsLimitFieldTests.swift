import Foundation
import Testing
@testable import Study

@Suite("A4 limit fields: whole numbers 0-9999, else the last valid value (3a criterion 31)")
struct ReviewSettingsLimitFieldTests {
    @Test func acceptsWholeNumbersInRange() {
        #expect(ReviewSettings.limit(from: "0") == 0)
        #expect(ReviewSettings.limit(from: "20") == 20)
        #expect(ReviewSettings.limit(from: " 200 ") == 200)
        #expect(ReviewSettings.limit(from: "9999") == 9999)
    }

    @Test func rejectsOutOfRangeAndNonNumbers() {
        #expect(ReviewSettings.limit(from: "10000") == nil)
        #expect(ReviewSettings.limit(from: "-1") == nil)
        #expect(ReviewSettings.limit(from: "") == nil)
        #expect(ReviewSettings.limit(from: "12.5") == nil)
        #expect(ReviewSettings.limit(from: "abc") == nil)
        #expect(ReviewSettings.limit(from: "99999999999999999999999") == nil)
    }
}
