import AppKit

/// P1 window: a non-activating floating panel ("Panel stealing focus"). It takes the keyboard
/// without activating Verbula, so the app that was active before ⌃⌥T stays active.
@MainActor
final class TranslationPanel: NSPanel {
    static let contentSize = NSSize(width: 800, height: 284)

    /// Esc (`cancelOperation:`), from the panel or forwarded by the source field.
    var onCancel: (() -> Void)?
    /// ⌘↩: copy the translation and close (criterion 12).
    var onCopyAndClose: (() -> Void)?

    /// "Fixado" (criterion 14): only a pinned panel can be dragged.
    var isPinned = false {
        didSet {
            isMovable = isPinned
            isMovableByWindowBackground = isPinned
        }
    }

    init() {
        // `.nonactivatingPanel` must be set at init; changing it later is unreliable.
        super.init(
            contentRect: NSRect(origin: .zero, size: Self.contentSize),
            styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        title = "Verbula"
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        titlebarSeparatorStyle = .none
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            standardWindowButton(button)?.isHidden = true
        }
        isFloatingPanel = true
        level = .floating
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false // dragging only while pinned (`isPinned`)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .utilityWindow
        collectionBehavior = [.moveToActiveSpace, .transient, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    /// ⌘↩ (Return or keypad Enter) wherever the focus is in the panel.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection([.command, .shift, .option, .control])
        if event.type == .keyDown, flags == [.command], event.keyCode == 36 || event.keyCode == 76 {
            onCopyAndClose?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}
