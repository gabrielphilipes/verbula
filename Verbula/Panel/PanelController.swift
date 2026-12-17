import AppKit
import SwiftUI
import Translate

/// Shows, refocuses and closes P1 (criteria 2, 9, 10).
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

    init(controller: TranslationController, provider: AppleTranslationProvider) {
        self.controller = controller
        self.provider = provider
        panel.onCancel = { [weak self] in self?.close() }
    }

    /// ⌃⌥T or "Traduzir…". While open, keeps the same panel and text and refocuses the field.
    func show() {
        if panel.isVisible {
            panel.orderFrontRegardless()
            panel.makeKey()
            sourceField.focus()
            return
        }

        let field = SourceFieldHandle()
        sourceField = field
        panel.contentView = makeContent(field: field)
        panel.setFrame(Self.centeredFrame(size: TranslationPanel.contentSize), display: false)
        panel.makeKeyAndOrderFront(nil)
        field.focus()
    }

    /// Esc. The panel never activated the app, so the previously active app keeps the focus.
    func close() {
        guard panel.isVisible else { return }
        controller.reset()
        provider.cancelPending()
        panel.orderOut(nil)
        panel.contentView = NSView()
    }

    private func makeContent(field: SourceFieldHandle) -> NSView {
        let background = NSVisualEffectView()
        background.material = .popover
        background.blendingMode = .behindWindow
        background.state = .active

        let hosting = NSHostingView(
            rootView: TranslationPanelView(controller: controller, provider: provider, sourceField: field)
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
