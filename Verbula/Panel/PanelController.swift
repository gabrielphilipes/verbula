import AppKit
import Capture
import Lexicon
import Study
import SwiftUI
import Translate

/// Shows, refocuses and closes P1 (criteria 2, 9, 10, 12-14).
///
/// Each opening builds a fresh `NSHostingView`, and each closing removes it. That gives the
/// `.translationTask` a deterministic lifecycle (AD-009: its view really disappears when the panel
/// closes) and a fresh, empty source field on every opening.
@MainActor
final class PanelController {
    private let controller: TranslationController
    private let provider: AppleTranslationProvider
    private let panel = TranslationPanel()
    private var sourceField = SourceFieldHandle()
    private let state = PanelState()
    private let speech = SpeechController()
    private let pasteboard = GeneralPasteboard()
    private let outsideClicks = OutsideClickMonitor()
    /// P2, the card of a clicked word (phase 2a), and what P1 needs for its clickable words.
    private let cards: WordCardController
    let words: PanelWords
    /// The app that was active when P1 opened; gets the focus back if Verbula became active (criterion 13).
    private var previousApp: NSRunningApplication?
    /// Services filled P1 and activated Verbula: closing hides the app (1b criterion 13).
    private var openedByService = false
    /// Called when P1 is about to close, while it still shows its translation (criterion 21).
    var onWillClose: (() -> Void)?
    /// Called after a successful copy, so the copied translation is recorded (criterion 21).
    var onDidCopy: (() -> Void)?
    /// Called right before the source field writes to the pasteboard (⌘C, ⌘X in the field).
    var onFieldWritesPasteboard: (() -> Void)?
    /// Called when the origin of the text in P1 changes: `.typed` when P1 opens empty or the author
    /// pastes over the text, `.selection` when it opens with the selection (1b criterion 11).
    var onSourceChanged: ((RecordSource) -> Void)?

    // MARK: P4 (1b S3)

    /// What the panel shows: P1 or P4, the capture result (same panel, criterion 17).
    private enum Content {
        case translation
        case capture
    }

    private var content: Content = .translation
    /// The capture and its OCR state while P4 is open; dropped when it closes (Q6). It reads the
    /// active pair from the controller at each recognition (1c criterion 35).
    private lazy var recognition = CaptureRecognition(recognizer: TextRecognizer()) { [controller] in controller.pair }
    private var recognitionTask: Task<Void, Never>?
    /// "Capturar de novo" in P4: start another capture through `Triggers` (criterion 22, AD-020).
    var onCaptureAgain: (() -> Void)?
    /// P4 is about to be replaced by P1 (⌃⌥T, ⌃⌥S or Services over P4, D5), while it still shows
    /// its translation: record it.
    var onWillLeaveCapture: (() -> Void)?

    init(controller: TranslationController, provider: AppleTranslationProvider, vocabulary: Vocabulary) {
        self.controller = controller
        self.provider = provider
        self.cards = WordCardController(vocabulary: vocabulary, speech: speech, capabilities: controller.capabilities)
        self.words = PanelWords(vocabulary: vocabulary)
        // 2a criterion 10: with a card open, Esc closes only the card.
        panel.onCancel = { [weak self] in
            guard let self else { return }
            if self.cards.isOpen { self.cards.close() } else { self.close() }
        }
        panel.onCopyAndClose = { [weak self] in self?.copyAndClose() }
    }

    /// ⌃⌥T or "Traduzir…". While open, keeps the same panel and text and refocuses the field.
    func show() {
        // D5: over P4, the completed translation is recorded and P4 becomes an empty P1.
        if panel.isVisible, content == .capture {
            leaveCapture()
            onSourceChanged?(.typed)
            return
        }
        if panel.isVisible {
            panel.orderFrontRegardless()
            panel.makeKey()
            sourceField.focus()
            return
        }
        open()
        onSourceChanged?(.typed)
    }

    /// Opens P1 with `text` as if it had been pasted: it translates at once (1b criterion 2).
    /// If P1 is already open, its completed translation is recorded and the text replaced (D5).
    func show(text: String, source: RecordSource) {
        closeWordCard()
        // D5: over P4, the completed translation is recorded and P1 takes its place.
        if panel.isVisible, content == .capture { leaveCapture() }
        if panel.isVisible {
            panel.orderFrontRegardless()
            panel.makeKey()
        } else {
            open()
        }
        sourceField.setText(text)
        sourceField.focus()
        // The paste rule records a completed translation being replaced, with its own source...
        controller.textChanged(text, pasted: true)
        // ...and only then the new text takes its source.
        onSourceChanged?(source)
    }

    /// Services › "Traduzir com Verbula" (1b criteria 12, 13). Services already made Verbula the
    /// active app, so closing P1 hands the activation back with `NSApp.hide(nil)`.
    func showFromService(text: String, source: RecordSource) {
        openedByService = true
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            show()
        } else {
            show(text: text, source: source)
        }
    }

    private func open() {
        // A Services close hid the app; the panel of a hidden app would not appear.
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousApp = frontmost == NSRunningApplication.current ? nil : frontmost

        let field = SourceFieldHandle()
        field.onWritePasteboard = { [weak self] in self?.onFieldWritesPasteboard?() }
        sourceField = field
        panel.contentView = makeContent(field: field)
        panel.setFrame(Self.centeredFrame(size: TranslationPanel.contentSize), display: false)
        panel.makeKeyAndOrderFront(nil)
        field.focus()
        outsideClicks.start(for: panel) { [weak self] in self?.outsideClick() }
    }

    /// Esc. The panel never activated the app, so the previously active app keeps the focus.
    func close() {
        guard panel.isVisible else { return }
        // 2a criterion 11: the card closes with the panel, saving nothing.
        closeWordCard()
        onWillClose?()
        outsideClicks.stop()
        speech.stop()
        setPinned(false)
        endCapture()
        controller.reset()
        provider.cancelPending()
        panel.orderOut(nil)
        panel.contentView = NSView()
        // Services activated Verbula (1b criterion 13), or a system prompt (model download) did;
        // hand the focus back.
        let previous = previousApp.flatMap { $0.isTerminated ? nil : $0 }
        let focus = PanelCloseFocus.decide(
            openedByService: openedByService,
            appIsActive: NSApp.isActive,
            otherWindowVisible: NSApp.windows.contains { $0 !== panel && $0.isVisible && $0.canBecomeMain },
            hasPreviousApp: previous != nil
        )
        switch focus {
        case .hideApp: NSApp.hide(nil)
        case .activatePrevious: previous?.activate(from: .current, options: [])
        case .keep: break
        }
        previousApp = nil
        openedByService = false
    }

    /// The active study language changed (1c criteria 33, 34), after `TranslationController.setPair`
    /// recorded the completed translation and emptied its state: an open P1 empties its field, and
    /// an open P4 drops the capture and its OCR result and becomes an empty P1.
    func activePairChanged() {
        guard panel.isVisible else { return }
        speech.stop()
        if content == .capture {
            endCapture()
            open()
        } else {
            sourceField.setText("")
            sourceField.focus()
        }
        onSourceChanged?(.typed)
    }

    /// "Copiar tradução" and the copy icon: copy and keep P1 open (criterion 12).
    private func copy() {
        if controller.copyTranslation(to: pasteboard) { onDidCopy?() }
    }

    /// ⌘↩: copy and close; with nothing to copy, P1 stays open.
    private func copyAndClose() {
        guard controller.copyTranslation(to: pasteboard) else { return }
        onDidCopy?()
        close()
    }

    private func setPinned(_ pinned: Bool) {
        state.isPinned = pinned
        panel.isPinned = pinned
    }

    /// Criterion 14: a click outside closes an unpinned P1. Not while the system download runs,
    /// whose prompt may live outside the panel.
    private func outsideClick() {
        guard !state.isPinned, !controller.isPreparingModels, !cards.containsMouse() else { return }
        close()
    }

    private func makeContent(field: SourceFieldHandle) -> NSView {
        wrap(
            TranslationPanelView(
                controller: controller,
                provider: provider,
                sourceField: field,
                state: state,
                speech: speech,
                cards: cards,
                words: words,
                actions: PanelActions(
                    copy: { [weak self] in self?.copy() },
                    textPasted: { [weak self] in self?.onSourceChanged?(.typed) },
                    textChanged: { [weak self] in self?.closeWordCard() },
                    openWord: { [weak self] in self?.openWord($0, side: $1, rect: $2, of: $3) },
                    togglePin: { [weak self] in
                        guard let self else { return }
                        self.setPinned(!self.state.isPinned)
                    }
                )
            )
        )
    }

    /// The panel material behind a SwiftUI root (P1 or P4).
    private func wrap(_ root: some View) -> NSView {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active

        let hosting = NSHostingView(rootView: root)
        // The panel has a fixed size; the SwiftUI content must not resize the window.
        hosting.sizingOptions = []
        hosting.translatesAutoresizingMaskIntoConstraints = false
        background.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: background.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: background.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: background.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: background.bottomAnchor),
        ])
        return background
    }

    // MARK: P4

    /// Shows P4 with `image` at once and recognizes its text, then translates it as pasted text with
    /// `source` (origin `capture`, criteria 17, 20, 25). `nil` = the capture failed: P4 shows
    /// "Nenhum texto encontrado" (criterion 22). The panel must be closed before the capture starts.
    func showCapture(_ image: CGImage?, source: RecordSource) {
        if panel.isVisible { close() }
        content = .capture
        onSourceChanged?(source)
        openCapture(height: CapturePanelView.initialHeight(for: image))
        recognitionTask?.cancel()
        guard let image else {
            recognition.showNoText()
            return
        }
        let recognition = recognition
        recognitionTask = Task { [weak self] in
            await recognition.recognize(image)
            guard let self, !Task.isCancelled, self.content == .capture,
                  case .text(let result) = recognition.phase
            else { return }
            self.controller.textChanged(result.text, pasted: true)
        }
    }

    private func openCapture(height: CGFloat) {
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousApp = frontmost == NSRunningApplication.current ? nil : frontmost

        panel.contentView = wrap(
            CapturePanelView(
                controller: controller,
                provider: provider,
                recognition: recognition,
                speech: speech,
                cards: cards,
                words: words,
                actions: CapturePanelActions(
                    copy: { [weak self] in self?.copy() },
                    captureAgain: { [weak self] in self?.onCaptureAgain?() },
                    heightChanged: { [weak self] in self?.resizeCapture(to: $0) },
                    openWord: { [weak self] in self?.openCaptureWord($0, anchor: $1, rect: $2, of: $3) }
                )
            )
        )
        panel.setFrame(Self.centeredFrame(size: NSSize(width: CapturePanelView.width, height: height)), display: false)
        panel.makeKeyAndOrderFront(nil)
        outsideClicks.start(for: panel) { [weak self] in self?.outsideClick() }
    }

    /// P4 grows or shrinks with its content and keeps its top edge.
    private func resizeCapture(to height: CGFloat) {
        guard content == .capture, panel.isVisible else { return }
        var frame = panel.frame
        guard abs(frame.height - height) > 0.5 else { return }
        frame.origin.y += frame.height - height
        frame.size.height = height
        panel.setFrame(frame, display: true)
    }

    // MARK: P2 (phase 2a)

    /// Closes the card, if one is open (2a criteria 11, 26). The pair change calls it through
    /// `TranslationController.onWillEmptyForNewPair`, before the panel empties.
    func closeWordCard() {
        cards.close()
    }

    /// 2a criteria 3, 8: the card of a word of the completed translation, saved in the study
    /// language the panel translated with, with the text's origin and the click's date.
    private func openWord(_ target: WordTarget, side: TextSide, rect: NSRect, of view: NSView) {
        guard let completed = controller.completedTranslation else { return }
        let context = words.context()
        guard let studyLanguageID = context.studyLanguageID else { return }
        let text = side == .source ? controller.sourceText : completed.translatedText
        guard let lookup = WordLookup(
            target: target, in: text, pair: controller.pair, studyLanguageID: studyLanguageID,
            source: context.source, date: Date()
        ) else { return }
        cards.open(lookup, anchor: side.panelAnchor, rect: rect, of: view)
    }

    /// 2a criteria 32, 33: the card of a word of P4's recognized text (clicked on the image or in
    /// the text), saved with the capture's origin and app, the click's date and the capture, which
    /// "Salvar" stores reduced; closing P4 without saving drops it with the rest of P4 (criterion 35).
    private func openCaptureWord(_ target: WordTarget, anchor: String, rect: NSRect, of view: NSView) {
        let context = words.context()
        guard content == .capture, case .text(let result) = recognition.phase,
              let completed = controller.completedTranslation, completed.sourceText == result.text,
              let studyLanguageID = context.studyLanguageID
        else { return }
        guard let lookup = WordLookup(
            target: target, in: result.text, pair: controller.pair, studyLanguageID: studyLanguageID,
            source: context.source, date: Date(), image: recognition.image
        ) else { return }
        cards.open(lookup, anchor: anchor, rect: rect, of: view)
    }

    /// D5: P4 becomes P1 in the same panel, after its translation is recorded.
    private func leaveCapture() {
        closeWordCard()
        onWillLeaveCapture?()
        speech.stop()
        endCapture()
        controller.reset()
        provider.cancelPending()
        open()
    }

    /// Drops the capture image and any OCR result still on its way (Q6).
    private func endCapture() {
        recognitionTask?.cancel()
        recognitionTask = nil
        if content == .capture { recognition.reset() }
        content = .translation
    }

    /// Centered on the visible area of the screen that contains the mouse pointer (criterion 2).
    private static func centeredFrame(size: NSSize) -> NSRect {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            return NSRect(origin: .zero, size: size)
        }
        let origin = NSPoint(
            x: (visible.midX - size.width / 2).rounded(),
            y: (visible.midY - size.height / 2).rounded()
        )
        return NSRect(origin: origin, size: size)
    }
}
