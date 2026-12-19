import AppKit
import Capabilities
import Lexicon
import Observation
import Study
import SwiftUI
import Translate

/// Opens and closes P2 (criteria 3, 10, 11, 26): one card at a time, in an `NSPopover` anchored on
/// the clicked word. Panels call `open(_:anchor:rect:of:)` from a word click and `close()` when they
/// close, change content or change the pair; `active` tells their text views which word to highlight.
///
/// Extension points: P4 and the J4 detail (S5) open cards with their own `anchor` names and the
/// same `WordLookup`.
@MainActor @Observable
final class WordCardController {
    /// The word of the open card, in the text view named `anchor` (criterion 3).
    struct ActiveWord: Equatable {
        let anchor: String
        let ranges: [NSRange]
    }

    private(set) var active: ActiveWord?

    @ObservationIgnored private let vocabulary: Vocabulary
    @ObservationIgnored private let speech: SpeechController
    @ObservationIgnored private let capabilities: LanguageCapabilities
    /// Explanations of saved words that go on after their card closes (criterion 17).
    @ObservationIgnored private let jobs: ExplanationJobs
    /// The card's own translator; its session lives only in the card view (AD-009).
    @ObservationIgnored private let provider = AppleTranslationProvider()
    @ObservationIgnored private var popover: NSPopover?
    @ObservationIgnored private var model: WordCardModel?
    @ObservationIgnored private var hosting: NSHostingController<WordCardView>?
    @ObservationIgnored private let outsideClicks = OutsideClickMonitor()
    @ObservationIgnored private lazy var delegate = PopoverDelegate { [weak self] popover in
        self?.didClose(popover)
    }

    init(vocabulary: Vocabulary, speech: SpeechController, capabilities: LanguageCapabilities) {
        self.vocabulary = vocabulary
        self.speech = speech
        self.capabilities = capabilities
        self.jobs = ExplanationJobs(vocabulary: vocabulary)
    }

    var isOpen: Bool { popover != nil }

    /// The ranges to highlight in the text view named `anchor`.
    func activeRanges(in anchor: String) -> [NSRange] {
        active?.anchor == anchor ? active?.ranges ?? [] : []
    }

    /// Criterion 3: the card of `lookup`, anchored on `rect` of `view`. A card already open closes first.
    func open(_ lookup: WordLookup, anchor: String, rect: NSRect, of view: NSView) {
        close()
        let popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = delegate
        let model = makeModel(lookup)
        let hosting = NSHostingController(rootView: makeView(model, anchor: anchor))
        hosting.sizingOptions = [.preferredContentSize]
        popover.contentViewController = hosting
        self.popover = popover
        self.hosting = hosting
        self.model = model
        active = ActiveWord(anchor: anchor, ranges: lookup.target.ranges)
        popover.show(relativeTo: rect, of: view, preferredEdge: .maxY)
        model.start(translator: provider)
        // Criterion 10: a click anywhere outside the card closes only the card.
        if let window = popover.contentViewController?.view.window {
            outsideClicks.start(for: window) { [weak self] in self?.close() }
        }
    }

    /// Criterion 30: "Ver só “<verbo>”" turns the open phrasal card into the card of its verb, in the
    /// same popover; the verb alone is highlighted.
    private func showVerb(of lookup: WordLookup, anchor: String) {
        guard let verb = lookup.target.phrasalVerb, let hosting, popover != nil else { return }
        let narrowed = lookup.narrowed(to: verb)
        model?.cancel()
        provider.cancelPending()
        if speech.speaking == .cardListen || speech.speaking == .cardSlow { speech.stop() }
        let model = makeModel(narrowed)
        self.model = model
        hosting.rootView = makeView(model, anchor: anchor)
        active = ActiveWord(anchor: anchor, ranges: verb.ranges)
        model.start(translator: provider)
    }

    private func makeModel(_ lookup: WordLookup) -> WordCardModel {
        WordCardModel(
            lookup: lookup,
            vocabulary: vocabulary,
            jobs: jobs,
            voiceLanguage: capabilities.voiceLanguage(for: lookup.pair.study),
            explains: WordExplainer.isAvailable(for: lookup.pair)
        )
    }

    private func makeView(_ model: WordCardModel, anchor: String) -> WordCardView {
        let lookup = model.lookup
        return WordCardView(
            model: model,
            provider: provider,
            speech: speech,
            close: { [weak self] in self?.close() },
            showVerb: lookup.target.phrasalVerb == nil ? nil : { [weak self] in
                self?.showVerb(of: lookup, anchor: anchor)
            }
        )
    }

    /// Esc, a click outside, the panel closing or changing (criteria 10, 11, 26): nothing unsaved is kept.
    func close() {
        guard let popover else { return }
        tearDown()
        popover.close()
    }

    /// Whether the pointer is over the card (P1 ignores its own outside click there).
    func containsMouse() -> Bool {
        guard let window = popover?.contentViewController?.view.window else { return false }
        return window.frame.contains(NSEvent.mouseLocation)
    }

    private func didClose(_ closed: NSPopover) {
        guard closed === popover else { return }
        tearDown()
    }

    private func tearDown() {
        outsideClicks.stop()
        model?.cancel()
        provider.cancelPending()
        if speech.speaking == .cardListen || speech.speaking == .cardSlow { speech.stop() }
        model = nil
        hosting = nil
        popover = nil
        active = nil
    }

    private final class PopoverDelegate: NSObject, NSPopoverDelegate {
        let onClose: @MainActor (NSPopover) -> Void

        init(onClose: @escaping @MainActor (NSPopover) -> Void) {
            self.onClose = onClose
        }

        func popoverDidClose(_ notification: Notification) {
            guard let popover = notification.object as? NSPopover else { return }
            MainActor.assumeIsolated { onClose(popover) }
        }
    }
}
