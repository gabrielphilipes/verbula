import AppKit
import Capabilities
import Lexicon
import Study
import Translate

/// The J4 detail's clickable words (2a criteria 36, 37, AD-064): the words of the block in the study
/// language open the same P2 as P1, saved in the active study language (the J4 lists only the active
/// pair's records, criterion 27) with the record's origin, app and date (Q16).
@MainActor
final class HistoryWords {
    let vocabulary: Vocabulary
    /// The main window's own card controller; one card at a time.
    let cards: WordCardController
    /// `StudyLanguage.id` of the active pair.
    private let studyLanguageID: () -> UUID?
    private var cache: (text: String, language: Locale.Language, targets: [WordTarget])?
    private var escMonitor: Any?

    init(vocabulary: Vocabulary, capabilities: LanguageCapabilities, studyLanguageID: @escaping () -> UUID?) {
        self.vocabulary = vocabulary
        self.cards = WordCardController(vocabulary: vocabulary, speech: SpeechController(), capabilities: capabilities)
        self.studyLanguageID = studyLanguageID
    }

    var activeStudyLanguageID: UUID? { studyLanguageID() }

    /// `WordTarget.all(in:language:)` of the last text asked for, kept until the text changes.
    func targets(in text: String, language: Locale.Language) -> [WordTarget] {
        if let cache, cache.text == text, cache.language == language { return cache.targets }
        let targets = WordTarget.all(in: text, language: language)
        cache = (text, language, targets)
        return targets
    }

    /// Criterion 36: the card of a word of `entry`'s block on `side`.
    func open(_ target: WordTarget, side: TextSide, of entry: HistoryEntry, pair: LanguagePair, rect: NSRect, in view: NSView) {
        guard let studyLanguageID = studyLanguageID() else { return }
        let text = side == .source ? entry.sourceText : entry.translatedText
        guard let lookup = WordLookup(
            target: target, in: text, pair: pair, studyLanguageID: studyLanguageID,
            source: RecordSource(origin: entry.origin, appName: entry.sourceAppName),
            date: entry.createdAt
        ) else { return }
        cards.open(lookup, anchor: side.historyAnchor, rect: rect, of: view)
    }

    /// Another record, another pair or the window closing: nothing unsaved is kept.
    func close() {
        cards.close()
    }

    /// Criterion 37: while the main window is key, Esc with a card open closes only the card (the
    /// card itself handles Esc when it has the focus).
    func watchEscape(in window: NSWindow) {
        guard escMonitor == nil else { return }
        escMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self, weak window] event in
            guard event.keyCode == 53, let window, event.window === window else { return event }
            let closed = MainActor.assumeIsolated { () -> Bool in
                guard let self, self.cards.isOpen else { return false }
                self.cards.close()
                return true
            }
            return closed ? nil : event
        }
    }

    func stopWatchingEscape() {
        if let escMonitor { NSEvent.removeMonitor(escMonitor) }
        escMonitor = nil
    }
}

extension TextSide {
    /// `WordCardController` anchor names of the J4 detail's two blocks.
    var historyAnchor: String {
        switch self {
        case .source: "j4.source"
        case .target: "j4.target"
        }
    }
}
