import Capabilities
import Foundation
import Testing
@testable import Translate

@Suite("DirectionDetector (criterion 7)")
struct DirectionDetectorTests {
    let detector = DirectionDetector()

    @Test func portugueseTextGoesToEnglish() {
        #expect(detector.direction(for: "Precisamos remarcar a reunião", in: pair) == pair.fromNative)
    }

    @Test func englishTextGoesToPortuguese() {
        #expect(detector.direction(for: "We need to figure out why", in: pair) == pair.fromStudy)
    }

    @Test(arguments: ["", "   ", "\n\t "])
    func emptyTextHasNoDirection(_ text: String) {
        #expect(detector.direction(for: text, in: pair) == nil)
    }

    @Test func thirdLanguagePicksOneOfThePair() throws {
        let direction = try #require(detector.direction(for: "Nous devons reporter la réunion de jeudi.", in: pair))
        #expect([pair.fromNative, pair.fromStudy].contains(direction))
        #expect(direction.source.languageCode != .french)
    }
}
