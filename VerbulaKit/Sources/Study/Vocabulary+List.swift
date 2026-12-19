import Foundation
import SwiftData
import Translate
import os

/// The reads of the J2 (2b S1). Every read goes through `revision`, so a view that calls them
/// refreshes after any write of `Vocabulary` (2b criterion 13); every write must bump `revision`.
extension Vocabulary {
    /// Every word of `studyLanguageID` with its contexts, in no particular order
    /// (`VocabularyList.results` sorts). Read again only after a write.
    public func words(studyLanguageID: UUID) -> [VocabularyWord] {
        let current = revision
        if let cached = wordsCache[studyLanguageID], cached.revision == current { return cached.words }
        let descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.studyLanguageID == studyLanguageID })
        do {
            let words = try context.fetch(descriptor).map(VocabularyWord.init)
            wordsCache[studyLanguageID] = (current, words)
            return words
        } catch {
            Self.listLogger.error("Reading the vocabulary failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    /// 2b criterion 2: the number of words of `studyLanguageID`, one study language of one native
    /// (the J2 subtitle, the sidebar and, in S5, the A2).
    public func wordCount(studyLanguageID: UUID) -> Int {
        _ = revision
        let descriptor = FetchDescriptor<WordEntry>(predicate: #Predicate { $0.studyLanguageID == studyLanguageID })
        do {
            return try context.fetchCount(descriptor)
        } catch {
            Self.listLogger.error("Counting the vocabulary failed: \(error.localizedDescription, privacy: .public)")
            return 0
        }
    }

    /// The reduced capture of a context (door 3), read only for the word the detail shows; `nil`
    /// when the context has none.
    public func imageData(occurrenceID: UUID) -> Data? {
        _ = revision
        var descriptor = FetchDescriptor<Occurrence>(predicate: #Predicate { $0.id == occurrenceID })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor).first)?.imageData
    }

    private static let listLogger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "io.github.gabrielphilipes.verbula",
        category: "vocabulary"
    )
}
