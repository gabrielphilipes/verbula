import Capabilities
import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
@testable import Capture
@testable import Lexicon
@testable import Study
@testable import Translate

@Suite("Door 3: the capture kept with a context is a PNG up to 800 px (2a criterion 33)")
struct CaptureImageReductionTests {
    @Test func longestSideGoesDownTo800() {
        #expect(CaptureImageReduction.size(width: 1600, height: 900) == (800, 450))
        #expect(CaptureImageReduction.size(width: 900, height: 2000) == (360, 800))
        #expect(CaptureImageReduction.size(width: 3000, height: 3) == (800, 1))
    }

    @Test func aSmallerCaptureIsNeverEnlarged() {
        #expect(CaptureImageReduction.size(width: 500, height: 300) == (500, 300))
        #expect(CaptureImageReduction.size(width: 800, height: 800) == (800, 800))
        #expect(CaptureImageReduction.size(width: 0, height: 10) == (0, 0))
    }

    @Test func pngHasTheReducedSize() throws {
        let image = try #require(testImage(width: 1680, height: 640))
        let data = try #require(CaptureImageReduction.png(from: image))
        let size = try pngSize(data)
        #expect(size.width == 800)
        #expect(size.height == 305)
    }

    @Test func pngOfASmallCaptureKeepsItsSize() throws {
        let image = try #require(testImage(width: 420, height: 180))
        let data = try #require(CaptureImageReduction.png(from: image))
        let size = try pngSize(data)
        #expect(size.width == 420)
        #expect(size.height == 180)
    }
}

@Suite("P4 words: recognized words placed in the recognized text (2a criterion 32)")
struct OCRWordPlacementTests {
    @Test func wordsAreFoundInTheAssembledText() {
        let result = OCRResult(lines: [
            boxedLine("Reducing cold start", row: 0),
            boxedLine("latency. Lazy loading", row: 1),
        ])
        #expect(result.text == "Reducing cold start latency. Lazy loading")
        let text = result.text as NSString
        #expect(result.placedWords.map { text.substring(with: $0.range) } == ["Reducing", "cold", "start", "latency", "Lazy", "loading"])
        // Each word keeps its own box.
        #expect(result.placedWords[3].box == result.lines[1].words[0].box)
    }

    @Test func aHyphenatedWordSplitInTwoLinesHasTwoBoxes() throws {
        let result = OCRResult(lines: [
            boxedLine("a well-", row: 0, words: ["a", "well"]),
            boxedLine("known fix", row: 1),
        ])
        #expect(result.text == "a well-known fix")
        let placed = result.placedWords
        let word = (result.text as NSString).range(of: "well-known")
        #expect(placed.boxes(overlapping: word).count == 2)
        #expect(placed.boxes(overlapping: (result.text as NSString).range(of: "fix")).count == 1)
        #expect(placed.boxes(overlapping: NSRange(location: 1, length: 1)).isEmpty)
    }

    @Test func aRepeatedWordIsPlacedAtEachOccurrence() {
        let result = OCRResult(lines: [boxedLine("the cat and the dog", row: 0)])
        #expect(result.placedWords.map(\.range.location) == [0, 4, 8, 12, 16])
    }

    @Test func wordsWithoutABoxAreLeftOut() {
        let line = OCRLine(
            text: "no box here",
            box: CGRect(x: 0.05, y: 0.9, width: 0.8, height: 0.05),
            words: [
                OCRWord(text: "no", box: nil),
                OCRWord(text: "box", box: CGRect(x: 0.2, y: 0.9, width: 0.1, height: 0.05)),
                OCRWord(text: "here", box: nil),
            ]
        )
        let placed = OCRResult(lines: [line]).placedWords
        #expect(placed.map(\.range) == [NSRange(location: 3, length: 3)])
    }

    /// A line whose words get boxes side by side, in order.
    private func boxedLine(_ text: String, row: Double, words: [String]? = nil) -> OCRLine {
        let base = line(text, row: row)
        let names = words ?? text.split(separator: " ").map { String($0).trimmingCharacters(in: .punctuationCharacters) }
        let width = base.box.width / Double(max(names.count, 1))
        let boxes = names.enumerated().map { index, name in
            OCRWord(text: name, box: CGRect(x: base.box.minX + Double(index) * width, y: base.box.minY, width: width, height: base.box.height))
        }
        return OCRLine(text: text, box: base.box, words: boxes)
    }
}

@MainActor
@Suite("Saving from P4 and the J4 detail (2a criteria 33-36)")
struct CaptureAndHistorySaveTests {
    static let pair = LanguagePair(native: Locale.Language(identifier: "pt-BR"), study: Locale.Language(identifier: "en"))

    let container: ModelContainer
    let english: StudyLanguage

    init() throws {
        container = try HistoryStoreLocation.makeInMemoryContainer()
        english = StudyLanguage(nativeLanguage: "pt-BR", studyLanguage: "en", createdAt: .now)
        container.mainContext.insert(english)
        try container.mainContext.save()
    }

    private func vocabulary() -> Vocabulary {
        Vocabulary(container: container, isPersistent: true, save: { try $0.save() })
    }

    private func lookup(
        _ form: String, in text: String, source: RecordSource, date: Date = .now, image: CGImage? = nil
    ) throws -> WordLookup {
        let target = try #require(WordTarget.all(in: text, language: Self.pair.study).first { $0.form == form })
        return try #require(WordLookup(
            target: target, in: text, pair: Self.pair, studyLanguageID: english.id,
            source: source, date: date, image: image
        ))
    }

    private func occurrences() throws -> [Occurrence] {
        try container.mainContext.fetch(FetchDescriptor<Occurrence>())
    }

    // Criterion 33
    @Test func savingFromP4KeepsTheReducedCaptureWithItsOriginAndApp() throws {
        let image = try #require(testImage(width: 1200, height: 600))
        let text = "Lazy loading trims the startup path, but caveats apply when modules are shared."
        try vocabulary().save(VocabularySave(
            lookup: try lookup("caveats", in: text, source: RecordSource(origin: .capture, appName: "Keynote"), image: image),
            translation: "ressalva", sentenceTranslation: "x"
        ))
        let occurrence = try #require(try occurrences().first)
        #expect(occurrence.origin == "capture")
        #expect(occurrence.sourceAppName == "Keynote")
        let data = try #require(occurrence.imageData)
        let size = try pngSize(data)
        #expect(size.width == 800)
        #expect(size.height == 400)
    }

    // Criteria 34, 36 (Q16): P1 and J4 save no image; J4 saves the record's origin, app and date.
    @Test func savingFromP1OrJ4KeepsNoImage() throws {
        let vocabulary = vocabulary()
        let recordDate = Date(timeIntervalSince1970: 1_765_000_000)
        try vocabulary.save(VocabularySave(
            lookup: try lookup("backlog", in: "The backlog grew.", source: .typed),
            translation: "acúmulo", sentenceTranslation: "x"
        ))
        try vocabulary.save(VocabularySave(
            lookup: try lookup("outage", in: "The outage was caused by a migration.",
                               source: RecordSource(origin: .selection, appName: "Safari"), date: recordDate),
            translation: "interrupção", sentenceTranslation: "y"
        ))
        let all = try occurrences()
        #expect(all.count == 2)
        #expect(all.allSatisfy { $0.imageData == nil })
        let fromJ4 = try #require(all.first { $0.form == "outage" })
        #expect(fromJ4.origin == "selection")
        #expect(fromJ4.sourceAppName == "Safari")
        #expect(fromJ4.createdAt == recordDate)
    }

    // Review N8: a failed save from P4 leaves no image behind; the next save of another word
    // stores only its own context, without the failed one's capture.
    @Test func failedSaveFromP4LeavesNoImage() throws {
        var fail = true
        let vocabulary = Vocabulary(container: container, isPersistent: true, save: { context in
            if fail { throw CocoaError(.fileWriteOutOfSpace) }
            try context.save()
        })
        let image = try #require(testImage(width: 900, height: 300))
        #expect(throws: CocoaError.self) {
            try vocabulary.save(VocabularySave(
                lookup: try lookup("caveats", in: "But caveats apply.", source: RecordSource(origin: .capture), image: image),
                translation: "ressalva", sentenceTranslation: "x"
            ))
        }
        fail = false
        try vocabulary.save(VocabularySave(lookup: try lookup("backlog", in: "The backlog grew.", source: .typed), translation: "a", sentenceTranslation: "y"))
        let fresh = ModelContext(container)
        let saved = try fresh.fetch(FetchDescriptor<Occurrence>())
        #expect(saved.map(\.form) == ["backlog"])
        #expect(saved.allSatisfy { $0.imageData == nil })
    }

    // Criterion 35: opening cards on a capture without saving writes nothing.
    @Test func openingWithoutSavingLeavesNothingOfTheCapture() throws {
        let vocabulary = vocabulary()
        let image = try #require(testImage(width: 900, height: 300))
        let lookup = try lookup("caveats", in: "But caveats apply.", source: RecordSource(origin: .capture), image: image)
        _ = vocabulary.word(key: lookup.key, studyLanguageID: english.id)
        _ = vocabulary.savedKeys(studyLanguageID: english.id)
        #expect(try occurrences().isEmpty)
        #expect(try container.mainContext.fetchCount(FetchDescriptor<WordEntry>()) == 0)
    }
}

/// An opaque image of `width` × `height` pixels, drawn in memory.
func testImage(width: Int, height: Int) -> CGImage? {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
              space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
          )
    else { return nil }
    context.setFillColor(CGColor(red: 0.12, green: 0.14, blue: 0.19, alpha: 1))
    context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    return context.makeImage()
}

/// Pixel size of PNG `data`, read back with ImageIO.
func pngSize(_ data: Data) throws -> (width: Int, height: Int) {
    let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
    #expect(CGImageSourceGetType(source) as String? == "public.png")
    let image = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
    return (image.width, image.height)
}
