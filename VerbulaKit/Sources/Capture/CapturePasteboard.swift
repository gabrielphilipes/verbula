import AppKit
import Foundation

/// The pasteboard as `CaptureFlow` sees it. With ⌃ held, `screencapture -i` puts the image on the
/// pasteboard instead of the file; the flow takes it from there and puts back what was there before.
/// Shares `PasteboardSnapshot` with the selection reader (`SelectionContracts.swift`).
@MainActor
public protocol CapturePasteboard: AnyObject {
    /// Changes every time something writes to the pasteboard.
    var changeCount: Int { get }
    /// All items with all their types.
    func snapshot() -> PasteboardSnapshot
    /// Replaces the contents with `snapshot` (all items and types).
    func restore(_ snapshot: PasteboardSnapshot)
    /// Encoded image data (PNG or TIFF) on the pasteboard now, if any.
    func imageData() -> Data?
}

/// `NSPasteboard.general` behind `CapturePasteboard`.
@MainActor
public final class SystemCapturePasteboard: CapturePasteboard {
    /// Marks a write as not worth keeping, so clipboard managers skip it (nspasteboard.org, criterion 37).
    public static let transientType = NSPasteboard.PasteboardType("org.nspasteboard.TransientType")

    private let pasteboard: NSPasteboard

    public init(pasteboard: NSPasteboard = .general) {
        self.pasteboard = pasteboard
    }

    public var changeCount: Int { pasteboard.changeCount }

    public func snapshot() -> PasteboardSnapshot {
        let items = (pasteboard.pasteboardItems ?? []).map { item in
            PasteboardItemSnapshot(entries: item.types.compactMap { type in
                item.data(forType: type).map { PasteboardItemSnapshot.Entry(type: type.rawValue, data: $0) }
            })
        }
        return PasteboardSnapshot(items: items)
    }

    public func restore(_ snapshot: PasteboardSnapshot) {
        pasteboard.clearContents()
        guard !snapshot.items.isEmpty else { return }
        let items = snapshot.items.map { item in
            let written = NSPasteboardItem()
            for representation in item.entries {
                written.setData(representation.data, forType: .init(representation.type))
            }
            written.setData(Data(), forType: Self.transientType)
            return written
        }
        pasteboard.writeObjects(items)
    }

    public func imageData() -> Data? {
        pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff)
    }
}
