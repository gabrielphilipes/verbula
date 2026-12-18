import Capabilities
import Foundation
import Lexicon
import Observation
import os
import Study
import Translate

/// State of one open P2 (Shape 2-5): the card for a lookup, the translations it waits for, the saved
/// word when its key exists, and "Salvar". One model per opening; `cancel()` drops everything in flight.
///
/// Extension points: S2 adds the dictionary, "nesta frase" and the explanation as `WordCard` sections
/// started in `start(translator:)`, and passes the finished explanation to `VocabularySave`; S6 shows
/// `isPersistent == false` and `saveFailed`.
@MainActor @Observable
final class WordCardModel {
    let lookup: WordLookup
    private(set) var card: WordCard
    /// The sentence translated on its own (Q13); "Salvar" waits for it (criterion 9).
    private(set) var sentenceTranslation: String?
    /// The word with this key in the lookup's study language; `nil` until saved (criteria 8, 20).
    private(set) var saved: SavedWord?
    /// Criterion 9: the indicator in "Salvar" appears only after 300 ms of waiting.
    private(set) var showsIndicator = false
    /// The last "Salvar" did not reach the disk (AD-065); the card keeps "Salvar" (S6 adds the line).
    private(set) var saveFailed = false
    /// Voice of the study language; `nil` hides "Ouvir" and "Lento" (criterion 7).
    let voiceLanguage: String?

    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private static let logger = Logger(subsystem: "io.github.gabrielphilipes.verbula", category: "word-card")
    static let indicatorDelay: Duration = .milliseconds(300)

    init(lookup: WordLookup, vocabulary: Vocabulary, voiceLanguage: String?) {
        self.lookup = lookup
        self.vocabulary = vocabulary
        self.voiceLanguage = voiceLanguage
        self.card = WordCard(title: lookup.title, partOfSpeech: lookup.partOfSpeech)
        // Criterion 20 (AD-062): a saved word shows what was saved, its class included (Q7).
        if let saved = vocabulary.word(key: lookup.key, studyLanguageID: lookup.studyLanguageID) {
            self.saved = saved
            card = WordCard(title: saved.lemma, partOfSpeech: saved.partOfSpeech, translation: saved.translation)
        }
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
        tasks.append(Task { [weak self] in
            try? await Task.sleep(for: Self.indicatorDelay)
            guard let self, !Task.isCancelled, self.isWaiting else { return }
            self.showsIndicator = true
        })
    }

    func cancel() {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
    }

    /// Translations still on their way (criterion 9).
    var isWaiting: Bool { card.translation == nil || sentenceTranslation == nil }

    var isPersistent: Bool { vocabulary.isPersistent }

    /// Criterion 22: the sentence is already a context of the saved word.
    var contextAlreadySaved: Bool { saved?.hasContext(lookup.sentence) ?? false }

    var canSave: Bool { !isWaiting && isPersistent && !contextAlreadySaved }

    /// "Salvar" / "Salva · adicionar este contexto" (criteria 8, 21): writes before the card changes.
    func save() {
        guard canSave, let translation = card.translation, let sentenceTranslation else { return }
        do {
            saved = try vocabulary.save(VocabularySave(
                lookup: lookup,
                translation: translation,
                sentenceTranslation: sentenceTranslation
            ))
            saveFailed = false
        } catch {
            saveFailed = true
        }
    }

    /// What "Ouvir" and "Lento" speak: the lemma, in the study language's voice (criterion 7).
    var speech: SpeechRequest? {
        voiceLanguage.map { SpeechRequest(text: card.title, voiceLanguage: $0) }
    }
}
