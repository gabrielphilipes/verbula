import Foundation
import Lexicon
import Observation
import os
import Study

/// One explanation being generated (criterion 14): the text so far, observed by the open card.
@MainActor @Observable
final class ExplanationJob {
    /// The Markdown so far (`ExplanationText`); empty until the first words arrive.
    private(set) var text = ""
    private(set) var isComplete = false
    /// The generation failed: the section disappears without a message (criterion 15).
    private(set) var failed = false

    /// Set by `ExplanationJobs.keep(_:)`: where the finished text is written.
    @ObservationIgnored fileprivate var onFinish: ((String) -> Void)?
    @ObservationIgnored fileprivate var onEnd: (() -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "word-card")

    init(stream: AsyncThrowingStream<String, Error>) {
        task = Task { [weak self] in
            do {
                for try await snapshot in stream {
                    self?.text = snapshot
                }
                guard let self, !Task.isCancelled else { return }
                self.isComplete = true
                if !self.text.isEmpty { self.onFinish?(self.text) }
            } catch {
                if !(error is CancellationError) {
                    Self.logger.error("Explanation failed: \(String(describing: error), privacy: .public)")
                }
                self?.failed = true
            }
            self?.onEnd?()
        }
    }

    /// What the card shows: `nil` after a failure (criterion 15).
    var generated: GeneratedText? {
        failed ? nil : GeneratedText(text, isComplete: isComplete)
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

/// Explanations that outlive their card (criterion 17, Q12, AD-067): once a word is saved (or a
/// saved word without explanation is reopened, criterion 20), its generation keeps going after the
/// card or the panel closes and the finished text is written with `Vocabulary.saveExplanation`, only
/// if the word exists and has none. A failure or the app quitting leaves `explanation == nil`.
@MainActor
final class ExplanationJobs {
    private struct Key: Hashable {
        let studyLanguageID: UUID
        let key: String
    }

    private let vocabulary: Vocabulary
    private var running: [Key: ExplanationJob] = [:]
    private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "word-card")

    init(vocabulary: Vocabulary) {
        self.vocabulary = vocabulary
    }

    /// The kept generation of a word, so a reopened card shows it instead of starting another.
    func job(key: String, studyLanguageID: UUID) -> ExplanationJob? {
        running[Key(studyLanguageID: studyLanguageID, key: key)]
    }

    /// Keeps `job` running for the saved word `key` and writes its text when it finishes.
    func keep(_ job: ExplanationJob, key: String, studyLanguageID: UUID) {
        let id = Key(studyLanguageID: studyLanguageID, key: key)
        guard running[id] == nil, !job.isComplete, !job.failed else { return }
        running[id] = job
        job.onFinish = { [vocabulary] text in
            do {
                try vocabulary.saveExplanation(text, key: key, studyLanguageID: studyLanguageID)
            } catch {
                Self.logger.error("Writing an explanation failed: \(String(describing: error), privacy: .public)")
            }
        }
        job.onEnd = { [weak self] in self?.running[id] = nil }
    }

    /// Whether `job` is kept (a card must not cancel it when it closes).
    func isKept(_ job: ExplanationJob) -> Bool {
        running.values.contains { $0 === job }
    }
}
