import Capabilities
import Foundation
import Lexicon
import Observation
import Study
import Translate
import Writing

/// "Salvar “<palavra>”" of the J3 corrections (3c criteria 30, 31; F7.4, AD-140): saves as P4 does,
/// the lemma of the `WordTarget` in the corrected sentence, its isolated translation and the
/// sentence's translation, with origin `writing` and no app; the explanation is generated like P4's
/// and written by `ExplanationJobs` when it finishes. The translations use this provider, whose
/// `.translationTask` lives in the main window (AD-009), whatever section it shows.
@MainActor @Observable
final class WritingSaver {
    enum State: Equatable {
        case saving
        /// "Não foi possível salvar. Tente de novo." (AD-065); the button stays.
        case failed
    }

    /// The saves in progress or failed, by correction.
    private(set) var states: [Correction.ID: State] = [:]
    @ObservationIgnored let provider = AppleTranslationProvider()
    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private let jobs: ExplanationJobs
    @ObservationIgnored private var tasks: [Correction.ID: Task<Void, Never>] = [:]

    init(vocabulary: Vocabulary) {
        self.vocabulary = vocabulary
        self.jobs = ExplanationJobs(vocabulary: vocabulary)
    }

    func save(_ correction: Correction, in document: WritingDocument, studyLanguageID: UUID) {
        guard states[correction.id] != .saving else { return }
        let pair = document.pair
        guard let found = document.saveTarget(for: correction.id),
              let lookup = WordLookup(
                target: found.target, in: found.text, pair: pair, studyLanguageID: studyLanguageID,
                source: RecordSource(origin: .writing, appName: nil), date: .now
              )
        else {
            states[correction.id] = .failed
            return
        }
        states[correction.id] = .saving
        let id = correction.id
        let provider = provider
        tasks[id] = Task { [weak self] in
            let direction = pair.fromStudy
            do {
                async let word = provider.translate(lookup.title, direction: direction)
                async let sentence = provider.translate(lookup.sentence, direction: direction)
                let (translatedWord, translatedSentence) = try await (word, sentence)
                try Task.checkCancellation()
                self?.finish(id, lookup: lookup, translation: WordCard.isolatedTranslation(translatedWord, of: lookup.title),
                             sentenceTranslation: translatedSentence.trimmingCharacters(in: .whitespacesAndNewlines))
            } catch {
                // Criterion 31: the window closed (`cancel`), nothing is saved and "Salvar" is back.
                guard self?.tasks[id] != nil else { return }
                self?.tasks[id] = nil
                self?.states[id] = error is CancellationError ? nil : .failed
            }
        }
    }

    private func finish(_ id: Correction.ID, lookup: WordLookup, translation: String, sentenceTranslation: String) {
        guard tasks[id] != nil else { return }
        tasks[id] = nil
        do {
            let saved = try vocabulary.save(VocabularySave(lookup: lookup, translation: translation, sentenceTranslation: sentenceTranslation))
            states[id] = nil
            // As P4 (AD-067): the explanation keeps going and is written when it finishes.
            if saved.needsExplanation, WordExplainer.isAvailable(for: lookup.pair) {
                let job = ExplanationJob(stream: WordExplainer.explanation(of: lookup.target, sentence: lookup.sentence, pair: lookup.pair))
                jobs.keep(job, key: saved.key, studyLanguageID: saved.studyLanguageID)
            }
        } catch {
            states[id] = .failed
        }
    }

    /// Criterion 31: the main window closed before the translations (or the data was erased):
    /// every save in progress is cancelled and its button is "Salvar" again.
    func cancel() {
        let saving = tasks
        tasks = [:]
        saving.values.forEach { $0.cancel() }
        provider.cancelPending()
        for id in saving.keys { states[id] = nil }
    }
}
