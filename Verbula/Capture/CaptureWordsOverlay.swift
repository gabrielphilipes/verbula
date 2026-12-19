import AppKit
import Lexicon
import SwiftUI

/// A clickable word of the P4 image (2a criterion 32): its target in the recognized text and the
/// boxes of the recognized words it covers (normalized, origin at the bottom-left, as Vision gives
/// them; two boxes for a word cut by a hyphen at the end of a line).
struct CaptureImageWord: Equatable {
    let target: WordTarget
    let boxes: [CGRect]
}

/// Draws the P4 image's clickable words over the capture (frame `p4-a`: `.shot .ow` and `.ow.hl`)
/// and opens the card of the clicked one, anchored on its box.
struct CaptureWordsOverlay: NSViewRepresentable {
    let words: [CaptureImageWord]
    /// Ranges of the word whose card is open, in the recognized text (lit on both sides).
    let active: [NSRange]
    let onWordClick: (WordTarget, NSRect, NSView) -> Void

    func makeNSView(context: Context) -> CaptureWordsView {
        CaptureWordsView()
    }

    func updateNSView(_ view: CaptureWordsView, context: Context) {
        view.words = words
        view.active = active
        view.onWordClick = { [weak view] target, rect in
            guard let view else { return }
            onWordClick(target, rect, view)
        }
    }
}

@MainActor
final class CaptureWordsView: NSView {
    var words: [CaptureImageWord] = [] {
        didSet {
            guard words != oldValue else { return }
            needsDisplay = true
            window?.invalidateCursorRects(for: self)
            wordElements = nil
        }
    }
    var active: [NSRange] = [] {
        didSet { if active != oldValue { needsDisplay = true } }
    }
    var onWordClick: ((WordTarget, NSRect) -> Void)?
    private var wordElements: [NSAccessibilityElement]?

    /// `.shot .ow`: a 1.5 pt light blue line under the word; `.ow.hl`: blue fill and a 2 pt ring.
    private static let underline = NSColor(srgbRed: 120 / 255, green: 170 / 255, blue: 1, alpha: 0.75)
    private static let activeFill = NSColor(srgbRed: 10 / 255, green: 132 / 255, blue: 1, alpha: 0.45)
    private static let activeRing = NSColor(srgbRed: 10 / 255, green: 132 / 255, blue: 1, alpha: 0.9)

    override var isFlipped: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        window?.invalidateCursorRects(for: self)
        wordElements = nil
    }

    /// A normalized Vision box in this view's (flipped) coordinates. Vision's word boxes touch their
    /// neighbours; 1 pt in from each side keeps the canvas gap between two words' underlines.
    private func rect(for box: CGRect) -> NSRect {
        let rect = NSRect(
            x: box.minX * bounds.width,
            y: (1 - box.maxY) * bounds.height,
            width: box.width * bounds.width,
            height: box.height * bounds.height
        )
        return rect.width > 4 ? rect.insetBy(dx: 1, dy: 0) : rect
    }

    private func isActive(_ word: CaptureImageWord) -> Bool {
        word.target.ranges.contains { range in active.contains { NSIntersectionRange($0, range).length > 0 } }
    }

    override func draw(_ dirtyRect: NSRect) {
        for word in words {
            let lit = isActive(word)
            for box in word.boxes {
                let rect = rect(for: box)
                if lit {
                    let path = NSBezierPath(roundedRect: rect, xRadius: 2, yRadius: 2)
                    Self.activeFill.setFill()
                    path.fill()
                    Self.activeRing.setStroke()
                    let ring = NSBezierPath(roundedRect: rect.insetBy(dx: -1, dy: -1), xRadius: 3, yRadius: 3)
                    ring.lineWidth = 2
                    ring.stroke()
                } else {
                    Self.underline.setFill()
                    NSBezierPath(rect: NSRect(x: rect.minX, y: rect.maxY - 1.5, width: rect.width, height: 1.5)).fill()
                }
            }
        }
    }

    private func word(at point: NSPoint) -> (CaptureImageWord, NSRect)? {
        for word in words {
            for box in word.boxes {
                let rect = rect(for: box)
                if rect.insetBy(dx: 0, dy: -2).contains(point) { return (word, rect) }
            }
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift, .command, .option, .control])
        if modifiers.isEmpty, event.clickCount == 1, let onWordClick,
           let (word, rect) = word(at: convert(event.locationInWindow, from: nil)) {
            onWordClick(word.target, rect)
            return
        }
        super.mouseDown(with: event)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Only the words take clicks; the rest of the image stays the image.
        guard let superview else { return nil }
        return word(at: convert(point, from: superview)) == nil ? nil : self
    }

    override func resetCursorRects() {
        for word in words {
            for box in word.boxes { addCursorRect(rect(for: box), cursor: .pointingHand) }
        }
    }

    // MARK: Accessibility (each word is a button "Abrir card")

    override func isAccessibilityElement() -> Bool { false }

    override func accessibilityChildren() -> [Any]? {
        if let wordElements { return wordElements }
        let elements = words.compactMap { word -> NSAccessibilityElement? in
            guard let box = word.boxes.first else { return nil }
            let element = CaptureWordElement()
            element.open = { [weak self] in
                guard let self else { return }
                self.onWordClick?(word.target, self.rect(for: box))
            }
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel(word.target.form)
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(rect(for: box))
            return element
        }
        wordElements = elements
        return elements
    }
}

/// One image word for VoiceOver: pressing it opens its card.
private final class CaptureWordElement: NSAccessibilityElement {
    var open: (() -> Void)?

    override func accessibilityPerformPress() -> Bool {
        open?()
        return open != nil
    }

    override func accessibilityCustomActions() -> [NSAccessibilityCustomAction]? {
        [NSAccessibilityCustomAction(name: String(localized: "Abrir card")) { [weak self] in
            self?.open?()
            return true
        }]
    }
}
