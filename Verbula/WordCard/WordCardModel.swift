import Capabilities
import Foundation
import Lexicon
import Observation
import os
import Study
import Translate

/// State of one open P2 (Shape 2-5): the card for a lookup, the translations it waits for, the
/// dictionary and the model texts (S2), the saved word when its key exists, and "Salvar". One model
/// per opening; `cancel()` drops everything in flight except an explanation `ExplanationJobs` keeps
/// for a saved word (criterion 17).
@MainActor @Observable
final class WordCardModel {
    let lookup: WordLookup
    private(set) var card: WordCard
    /// The sentence translated on its own (Q13); "Salvar" waits for it (criterion 9).
    private(set) var sentenceTranslation: String?
    /// The word with this key in the lookup's study language; `nil` until saved (criteria 8, 20).
    /// Read again at each use, so a word deleted in the J2 while the card is open shows unsaved and
    /// "Salvar" creates it again (2b criterion 31).
    var saved: SavedWord? {
        guard let savedWord else { return nil }
        return vocabulary.word(key: savedWord.key, studyLanguageID: savedWord.studyLanguageID)
    }
    private var savedWord: SavedWord?
    /// Criterion 9: the indicator in "Salvar" appears only after 300 ms of waiting.
    private(set) var showsIndicator = false
    /// The explanation's skeleton lines also wait 300 ms (common Loading state).
    private(set) var showsGeneratedSkeleton = false
    /// The last "Salvar" did not reach the disk (AD-065); the card keeps "Salvar" and says so (criterion 44).
    private(set) var saveFailed = false
    /// Voice of the study language; `nil` hides "Ouvir" and "Lento" (criterion 7).
    let voiceLanguage: String?
    /// The explanation being generated for this card (criterion 14), or kept for the saved word.
    private(set) var explanationJob: ExplanationJob?

    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private let jobs: ExplanationJobs
    /// The on-device model runs here and supports the native language (criteria 12, 14, 15).
    @ObservationIgnored private let explains: Bool
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "word-card")
    static let indicatorDelay: Duration = .milliseconds(300)

    init(lookup: WordLookup, vocabulary: Vocabulary, jobs: ExplanationJobs, voiceLanguage: String?, explains: Bool) {
        self.lookup = lookup
        self.vocabulary = vocabulary
        self.jobs = jobs
        self.voiceLanguage = voiceLanguage
        self.explains = explains
        self.card = WordCard(title: lookup.title, partOfSpeech: lookup.partOfSpeech)
        // Criterion 20 (AD-062): a saved word shows what was saved, its class included (Q7), without
        // generating again; only a missing explanation (`nil`) is generated (in `start`).
        if let saved = vocabulary.word(key: lookup.key, studyLanguageID: lookup.studyLanguageID) {
            self.savedWord = saved
            card = WordCard(
                title: saved.lemma,
                partOfSpeech: saved.partOfSpeech,
                translation: saved.translation,
                definition: saved.definition,
                explanation: saved.explanation.map { GeneratedText($0, isComplete: true) }
            )
        }
    }

    /// The card as drawn: the explanation comes from its job while one runs (criterion 14).
    var shownCard: WordCard {
        var shown = card
        if let explanationJob { shown.explanation = explanationJob.generated }
        return shown
    }

    /// Starts the translations with the card's own provider, whose `.translationTask` lives in the
    /// card view (AD-009): the word's isolated translation (unless it is saved) and the sentence.
    func start(translator: any TranslationProvider) {
        let direction = lookup.pair.fromStudy
        if card.translation == nil {
            let word = card.title
            tasks.append(Task { [weak self] in
                do {
                    let translated = try await translator.translate(word, direction: direction)
                    self?.card.translation = WordCard.isolatedTranslation(translated, of: word)
                } catch {
                    if !(error is CancellationError) { Self.logger.error("Word translation failed: \(String(describing: error), privacy: .public)") }
                }
            })
        }
        let sentence = lookup.sentence
        tasks.append(Task { [weak self] in
            do {
                let translated = try await translator.translate(sentence, direction: direction)
                self?.sentenceTranslation = translated.trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                if !(error is CancellationError) { Self.logger.error("Sentence translation failed: \(String(describing: error), privacy: .public)") }
            }
        })
        startDictionaryAndModel()
        tasks.append(Task { [weak self] in
            try? await Task.sleep(for: Self.indicatorDelay)
            guard let self, !Task.isCancelled else { return }
            self.showsGeneratedSkeleton = true
            guard self.isWaiting else { return }
            self.showsIndicator = true
        })
    }

    /// Criteria 12-14, 20: the dictionary (a new word only), the "nesta frase" line for this
    /// sentence and the explanation, unless the saved word has one. Without the model, nothing is
    /// generated and the line and the section never appear (criterion 15).
    private func startDictionaryAndModel() {
        let pair = lookup.pair
        let title = card.title
        let target = lookup.target
        if saved == nil {
            // Criteria 13, 31: a phrasal or an expression reads its first verb's "PHRASAL VERBS".
            tasks.append(Task { [weak self] in
                let definition = await Task.detached(priority: .userInitiated) {
                    DictionaryLookup.definition(of: target, language: pair.study)
                }.value
                guard !Task.isCancelled else { return }
                self?.card.definition = definition
            })
        }
        guard explains else { return }
        let form = lookup.target.form
        let sentence = lookup.sentence
        tasks.append(Task { [weak self] in
            do {
                for try await line in WordExplainer.senseInSentence(word: form, sentence: sentence, pair: pair) {
                    self?.card.senseInSentence = GeneratedText(line, isComplete: false)
                }
                if let line = self?.card.senseInSentence?.text { self?.card.senseInSentence = GeneratedText(line, isComplete: true) }
            } catch {
                if !(error is CancellationError) { Self.logger.error("Sense in sentence failed: \(String(describing: error), privacy: .public)") }
                self?.card.senseInSentence = nil
            }
        })
        if let saved {
            guard saved.needsExplanation else { return }
            // Criterion 20 (Q18): generated again and written when it finishes, even if the card closes.
            if let running = jobs.job(key: saved.key, studyLanguageID: saved.studyLanguageID) {
                explanationJob = running
            } else {
                let job = ExplanationJob(stream: WordExplainer.explanation(word: title, sentence: sentence, pair: pair))
                jobs.keep(job, key: saved.key, studyLanguageID: saved.studyLanguageID)
                explanationJob = job
            }
        } else {
            explanationJob = ExplanationJob(stream: WordExplainer.explanation(word: title, sentence: sentence, pair: pair))
        }
    }

    func cancel() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        // Criterion 11: nothing unsaved is kept; a kept explanation goes on (criterion 17).
        if let explanationJob, !jobs.isKept(explanationJob) { explanationJob.cancel() }
    }

    /// Translations still on their way (criterion 9).
    var isWaiting: Bool { card.translation == nil || sentenceTranslation == nil }

    var isPersistent: Bool { vocabulary.isPersistent }

    /// Criterion 22: the sentence is already a context of the saved word.
    var contextAlreadySaved: Bool { saved?.hasContext(lookup.sentence) ?? false }

    var canSave: Bool { !isWaiting && isPersistent && !contextAlreadySaved }

    /// Criteria 43, 44 (AD-065): the line beside "Salvar" when the vocabulary is only in memory or
    /// the last save did not reach the disk.
    var message: String? {
        if !isPersistent { return String(localized: "O vocabulário não está sendo salvo neste Mac.") }
        if saveFailed { return String(localized: "Não foi possível salvar. Tente de novo.") }
        return nil
    }

    /// "Salvar" / "Salva · adicionar este contexto" (criteria 8, 21): writes before the card changes.
    func save() {
        guard canSave, let translation = card.translation, let sentenceTranslation else { return }
        // AD-067: the explanation only when its generation finished; otherwise `ExplanationJobs`
        // writes it when it does (criterion 17).
        let finished = explanationJob.flatMap { $0.isComplete && !$0.text.isEmpty ? $0.text : nil }
        do {
            let saved = try vocabulary.save(VocabularySave(
                lookup: lookup,
                translation: translation,
                sentenceTranslation: sentenceTranslation,
                definition: card.definition,
                explanation: finished
            ))
            self.savedWord = saved
            saveFailed = false
            if let explanationJob, saved.needsExplanation {
                jobs.keep(explanationJob, key: saved.key, studyLanguageID: saved.studyLanguageID)
            }
        } catch {
            saveFailed = true
        }
    }

    /// What "Ouvir" and "Lento" speak: the lemma, in the study language's voice (criterion 7).
    var speech: SpeechRequest? {
        voiceLanguage.map { SpeechRequest(text: card.title, voiceLanguage: $0) }
    }
}
