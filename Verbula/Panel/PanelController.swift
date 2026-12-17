import AppKit
import Capture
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

    init(controller: TranslationController, provider: AppleTranslationProvider) {
        self.controller = controller
        self.provider = provider
        panel.onCancel = { [weak self] in self?.close() }
        panel.onCopyAndClose = { [weak self] in self?.copyAndClose() }
    }

    /// ⌃⌥T or "Traduzir…". While open, keeps the same panel and text and refocuses the field.
    func show() {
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
        onWillClose?()
        outsideClicks.stop()
        speech.stop()
        setPinned(false)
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
        guard !state.isPinned, !controller.isPreparingModels else { return }
        close()
    }

    private func makeContent(field: SourceFieldHandle) -> NSView {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active

        let hosting = NSHostingView(
            rootView: TranslationPanelView(
                controller: controller,
                provider: provider,
                sourceField: field,
                state: state,
                speech: speech,
                actions: PanelActions(
                    copy: { [weak self] in self?.copy() },
                    textPasted: { [weak self] in self?.onSourceChanged?(.typed) },
                    togglePin: { [weak self] in
                        guard let self else { return }
                        self.setPinned(!self.state.isPinned)
                    }
                )
            )
        )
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
