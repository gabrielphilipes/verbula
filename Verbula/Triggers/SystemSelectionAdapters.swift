import AppKit
import ApplicationServices
import Capture
import CoreGraphics

/// `kAXSelectedTextAttribute` of the focused element, with a short messaging timeout so a hung app
/// cannot freeze Verbula (criterion 39). Called off the main thread.
struct SystemAccessibilityReader: AccessibilityTextReading {
    func selectedText(pid: pid_t, messagingTimeout: Float) -> AccessibilityRead {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, messagingTimeout)
        var focused: CFTypeRef?
        let focusError = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        guard focusError == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else {
            return .failed(code: focusError.rawValue)
        }
        let element = focused as! AXUIElement // swiftlint:disable:this force_cast - type checked above
        AXUIElementSetMessagingTimeout(element, messagingTimeout)
        var value: CFTypeRef?
        let textError = AXUIElementCopyAttributeValue(element, kAXSelectedTextAttribute as CFString, &value)
        guard textError == .success, let text = value as? String else {
            return .failed(code: textError.rawValue)
        }
        return .text(text)
    }
}

/// Posts each key event only to the given process (criterion 4). A private event source keeps the
/// modifiers the author is still holding (⌃⌥ of the shortcut) out of the event.
@MainActor
final class SystemKeyEventPoster: KeyEventPosting {
    func post(_ stroke: KeyStroke, to pid: pid_t) {
        let source = CGEventSource(stateID: .privateState)
        guard let event = CGEvent(keyboardEventSource: source, virtualKey: stroke.keyCode, keyDown: stroke.isKeyDown) else {
            return
        }
        event.flags = CGEventFlags(rawValue: stroke.flags)
        event.postToPid(pid)
    }
}

/// The general `NSPasteboard`, read and restored item by item, type by type (criterion 5).
@MainActor
final class SystemPasteboard: PasteboardAccess {
    private var pasteboard: NSPasteboard { .general }

    var changeCount: Int { pasteboard.changeCount }

    var types: [String] {
        (pasteboard.pasteboardItems ?? []).flatMap { $0.types.map(\.rawValue) }
    }

    func snapshot() -> PasteboardSnapshot {
        let items = (pasteboard.pasteboardItems ?? []).map { item in
            PasteboardItemSnapshot(entries: item.types.compactMap { type in
                item.data(forType: type).map { .init(type: type.rawValue, data: $0) }
            })
        }
        return PasteboardSnapshot(items: items)
    }

    func string() -> String? {
        pasteboard.string(forType: .string)
    }

    func restore(_ snapshot: PasteboardSnapshot, addingType extraType: String) {
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return }
        let items = snapshot.items.map { snapshotItem in
            let item = NSPasteboardItem()
            for entry in snapshotItem.entries {
                item.setData(entry.data, forType: NSPasteboard.PasteboardType(entry.type))
            }
            item.setData(Data(), forType: NSPasteboard.PasteboardType(extraType))
            return item
        }
        pasteboard.writeObjects(items)
    }
}

@MainActor
final class SystemFrontmostApp: FrontmostAppProviding {
    var frontmostPID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }
}
